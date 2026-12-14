#!/usr/bin/env bash
# A venv for supplied development tools, never project site-packages.
set -euo pipefail
source /tmp/modules/sources.sh
source /tmp/modules/versions/python-tools.env
dnf "${dnf_options[@]}" -y install patchelf
dnf "${dnf_options[@]}" clean all
rm -rf /var/cache/dnf
task_dir=$(mktemp -d)
trap 'rm -rf "$task_dir"' EXIT
export UV_CACHE_DIR="$task_dir/uv-cache" PIP_CACHE_DIR="$task_dir/pip-cache"
case "$TARGETARCH" in
    arm64) uv_arch=aarch64; uv_sha=$UV_ARM64_SHA256 ;;
    amd64) uv_arch=x86_64; uv_sha=$UV_AMD64_SHA256 ;;
    *) echo "Unsupported target architecture: $TARGETARCH" >&2; exit 1 ;;
esac
uv_archive="uv-${UV_VERSION}-${uv_arch}.tar.gz"
fetch "$uv_archive" \
    "https://github.com/astral-sh/uv/releases/download/${UV_VERSION}/uv-${uv_arch}-unknown-linux-gnu.tar.gz" "$uv_sha"
tar -xzf "$task_dir/$uv_archive" -C "$task_dir"
install -m 0755 "$task_dir/uv-${uv_arch}-unknown-linux-gnu/uv" /usr/local/bin/uv
install -m 0755 "$task_dir/uv-${uv_arch}-unknown-linux-gnu/uvx" /usr/local/bin/uvx

# A secret holds optional authenticated index configuration, not image metadata.
python_index_url=https://pypi.org/simple
if [[ -s /run/secrets/python-index ]]; then
    # One URL only; no extra public fallback. uv redacts credentials in output.
    python_index_url=$(cat /run/secrets/python-index)
elif [[ $SOURCE_MODE == restricted ]]; then
    echo 'Restricted Python builds require the python-index secret (approved index URL).' >&2
    exit 1
fi
index_options=(--default-index "$python_index_url")
uv venv --python /opt/python/bin/python3 /opt/python-tools
# Native sdists (for example psutil on a new free-threaded ABI) use the same
# locked backends. No isolated build environment may fetch unpinned dependencies.
select_locked() {
    awk -v packages="$1" '/^[a-zA-Z]/{keep=($0 ~ "^(" packages ")==")} keep' \
        /tmp/modules/python-tools.lock > "$2"
    test -s "$2"
}
select_locked 'pip|setuptools|wheel|packaging' "$task_dir/bootstrap.lock"
uv pip install --python /opt/python-tools/bin/python --no-cache --require-hashes \
    --only-binary :all: "${index_options[@]}" -r "$task_dir/bootstrap.lock"
select_locked pip "$task_dir/pip.lock"
uv pip install --python /opt/python/bin/python3 --no-cache --require-hashes \
    --only-binary :all: "${index_options[@]}" -r "$task_dir/pip.lock"
uv pip install --python /opt/python-tools/bin/python --no-cache --require-hashes \
    --no-build-isolation "${index_options[@]}" -r /tmp/modules/python-tools.lock
install -m 0644 /tmp/modules/python-tools.lock /etc/dev-environment/python-tools.lock

# Project test dependencies are declared by the fixture and installed in its own
# venv at test time. Retain their hash-checked wheels for offline verification.
select_locked 'pytest|iniconfig|packaging|pluggy|pygments' "$task_dir/project-tests.lock"
/opt/python-tools/bin/python -m pip --isolated download --no-cache-dir --require-hashes \
    --only-binary :all: --index-url "$python_index_url" \
    --dest /opt/dev-environment/wheels/project-tests -r "$task_dir/project-tests.lock"
install -m 0644 "$task_dir/project-tests.lock" /etc/dev-environment/project-tests.lock

# Build the matching Python runtime from the same verified Thrift release.
mkdir "$task_dir/thrift"
tar -xzf /opt/dev-environment/sources/thrift.tar.gz -C "$task_dir/thrift" --strip-components=1
/opt/python-tools/bin/python -m pip wheel --no-deps --no-build-isolation \
    --no-index --wheel-dir /opt/dev-environment/wheels "$task_dir/thrift/lib/py"
uv pip install --python /opt/python-tools/bin/python --no-index \
    /opt/dev-environment/wheels/thrift-*.whl
printf '#!/bin/sh\nexec /opt/python-tools/bin/python "$@"\n' > "$task_dir/python-tools"
install -m 0755 "$task_dir/python-tools" /usr/local/bin/python-tools
# An unseeded project venv must not send a bare pip install to the image Python.
printf '#!/bin/sh\nexec python -m pip "$@"\n' > "$task_dir/pip"
for command in pip pip3; do
    install -m 0755 "$task_dir/pip" "/opt/python/bin/$command"
done
# Only environment-independent CLIs go on PATH. Interpreter-bound tools
# (pytest, mypy, IPython, etc.) require an explicit interpreter or project install.
for command in ruff ty pre-commit tox nox twine; do
    ln -s "/opt/python-tools/bin/$command" "/usr/local/bin/$command"
done

/usr/bin/python3 - "$UV_VERSION" <<'PY'
import json, subprocess, sys
from pathlib import Path
p = Path('/etc/dev-environment/versions.json')
v = json.loads(p.read_text())
v['external_tools']['uv'] = v['external_tools']['uvx'] = sys.argv[1]
v['python_packages'] = json.loads(subprocess.check_output([
    '/opt/python-tools/bin/python', '-c',
    'import importlib.metadata as m, json, re; print(json.dumps({re.sub(r"[-_.]+", "-", d.metadata["Name"]).lower(): d.version for d in m.distributions()}))'
], text=True))
p.write_text(json.dumps(v) + '\n')
PY
