#!/usr/bin/env bash
# A venv for supplied development tools, never project site-packages.
set -euo pipefail
source /tmp/modules/sources.sh
dnf "${dnf_options[@]}" -y install patchelf
dnf "${dnf_options[@]}" clean all
rm -rf /var/cache/dnf
task_dir=$(mktemp -d)
trap 'rm -rf "$task_dir"' EXIT
export UV_CACHE_DIR="$task_dir/uv-cache" PIP_CACHE_DIR="$task_dir/pip-cache"
case "$TARGETARCH" in
    arm64) uv_arch=aarch64; uv_sha=9c7ffc5ef480251577f6388ef1c09b5d717a61df5b23bdbd03ebf63ee9102767 ;;
    amd64) uv_arch=x86_64; uv_sha=0bfe1e1319fcf977189b2cae1e39de6525f9412714a580b5c6d209d03e7dceab ;;
    *) echo "Unsupported target architecture: $TARGETARCH" >&2; exit 1 ;;
esac
fetch "uv-0.13.15-${uv_arch}.tar.gz" \
    "https://github.com/astral-sh/uv/releases/download/0.13.15/uv-${uv_arch}-unknown-linux-gnu.tar.gz" "$uv_sha"
tar -xzf "$task_dir/uv-0.13.15-${uv_arch}.tar.gz" -C "$task_dir"
install -m 0755 "$task_dir/uv-${uv_arch}-unknown-linux-gnu/uv" /usr/local/bin/uv
install -m 0755 "$task_dir/uv-${uv_arch}-unknown-linux-gnu/uvx" /usr/local/bin/uvx

# A secret holds optional authenticated index configuration, not image metadata.
index_options=(--default-index https://pypi.org/simple)
if [[ -s /run/secrets/python-index ]]; then
    # One URL only; no extra public fallback. uv redacts credentials in output.
    index_options=(--default-index "$(cat /run/secrets/python-index)")
elif [[ $SOURCE_MODE == restricted ]]; then
    echo 'Restricted Python builds require the python-index secret (approved index URL).' >&2
    exit 1
fi
uv venv --python /opt/python/bin/python3 /opt/python-tools
# Native sdists (for example psutil on a new free-threaded ABI) use the same
# locked backends. No isolated build environment may fetch unpinned dependencies.
awk '/^[a-zA-Z]/{keep=($0 ~ /^(pip|setuptools|wheel|packaging)==/)} keep' \
    /tmp/modules/python-tools.lock > "$task_dir/bootstrap.lock"
uv pip install --python /opt/python-tools/bin/python --no-cache --require-hashes \
    --only-binary :all: "${index_options[@]}" -r "$task_dir/bootstrap.lock"
awk '/^[a-zA-Z]/{keep=($0 ~ /^pip==/)} keep' \
    /tmp/modules/python-tools.lock > "$task_dir/pip.lock"
uv pip install --python /opt/python/bin/python3 --no-cache --require-hashes \
    --only-binary :all: "${index_options[@]}" -r "$task_dir/pip.lock"
uv pip install --python /opt/python-tools/bin/python --no-cache --require-hashes \
    --no-build-isolation "${index_options[@]}" -r /tmp/modules/python-tools.lock
install -m 0644 /tmp/modules/python-tools.lock /etc/dev-environment/python-tools.lock

# Build the matching Python runtime from the same verified Thrift release.
tar -xzf /opt/dev-environment/sources/thrift-0.25.0.tar.gz -C "$task_dir"
/opt/python-tools/bin/python -m pip wheel --no-deps --no-build-isolation \
    --no-index --wheel-dir /opt/dev-environment/wheels "$task_dir/thrift-0.25.0/lib/py"
uv pip install --python /opt/python-tools/bin/python --no-index \
    --find-links /opt/dev-environment/wheels thrift==0.25.0
printf '#!/bin/sh\nexec /opt/python-tools/bin/python "$@"\n' > "$task_dir/python-tools"
install -m 0755 "$task_dir/python-tools" /usr/local/bin/python-tools

/usr/bin/python3 - <<'PY'
import json, subprocess
from pathlib import Path
p = Path('/etc/dev-environment/versions.json')
v = json.loads(p.read_text())
v['external_tools']['uv'] = v['external_tools']['uvx'] = '0.13.15'
v['python_packages'] = json.loads(subprocess.check_output([
    '/opt/python-tools/bin/python', '-c',
    'import importlib.metadata as m, json, re; print(json.dumps({re.sub(r"[-_.]+", "-", d.metadata["Name"]).lower(): d.version for d in m.distributions()}))'
], text=True))
p.write_text(json.dumps(v) + '\n')
PY
