#!/usr/bin/env bash
set -euo pipefail
source /tmp/modules/sources.sh
# CPython 3.15 no longer falls back to its bundled C decimal implementation.
dnf "${dnf_options[@]}" -y install mpdecimal-devel
dnf "${dnf_options[@]}" clean all
rm -rf /var/cache/dnf
case "$PYTHON_VERSION" in
    3.14.11) python_sha=700b6544c39dab58dcde2d9358e77a3408995aa1bf9fa6eb51105432fe4e6335 ;;
    3.15.3) python_sha=56662f9aa410e0477977b21dcda5f81884e5e0083c915e7259d2f4ccde4fb1a8 ;;
    *) echo "Unsupported Python version: $PYTHON_VERSION; pin its checksum first." >&2; exit 1 ;;
esac
configure_options=(--prefix=/opt/python --enable-shared --with-ensurepip=install)
case "$PYTHON_VARIANT" in
    gil) ;;
    nogil) configure_options+=(--disable-gil) ;;
    *) echo "Unknown PYTHON_VARIANT: $PYTHON_VARIANT" >&2; exit 1 ;;
esac
task_dir=$(mktemp -d)
trap 'rm -rf "$task_dir"' EXIT
export PIP_CACHE_DIR="$task_dir/pip-cache"
fetch "Python-${PYTHON_VERSION}.tar.xz" \
    "https://www.python.org/ftp/python/${PYTHON_VERSION}/Python-${PYTHON_VERSION}.tar.xz" "$python_sha"
tar -xJf "$task_dir/Python-${PYTHON_VERSION}.tar.xz" -C "$task_dir"
cd "$task_dir/Python-${PYTHON_VERSION}"
./configure "${configure_options[@]}"
make -j"${BUILD_JOBS}"
make install
echo /opt/python/lib > /etc/ld.so.conf.d/python.conf
ldconfig
ln -s python3 /opt/python/bin/python
ln -s pip3 /opt/python/bin/pip
/opt/python/bin/python3 -c 'import _decimal, _tkinter, _gdbm, _uuid, bz2, ctypes, curses, lzma, readline, sqlite3, ssl, compression.zstd'

tar -xjf /opt/dev-environment/sources/boost_1_93_0.tar.bz2 -C "$task_dir"
cd "$task_dir/boost_1_93_0"
python_minor=${PYTHON_VERSION%.*}
python_include=$(/opt/python/bin/python3 -c 'import sysconfig; print(sysconfig.get_path("include"))')
printf 'using python : %s : /opt/python/bin/python3 : %s : /opt/python/lib ;\n' \
    "$python_minor" "$python_include" > "$task_dir/user-config.jam"
./bootstrap.sh --prefix=/opt/boost --with-python=/opt/python/bin/python3 --with-libraries=python
./b2 --user-config="$task_dir/user-config.jam" -j"${BUILD_JOBS}" \
    --with-python python="$python_minor" variant=release link=shared threading=multi --layout=system install
ldconfig

python3 - "$PYTHON_VERSION" "$PYTHON_VARIANT" <<'PY'
import json, sys
from pathlib import Path
p = Path('/etc/dev-environment/versions.json')
v = json.loads(p.read_text())
v['python'] = {'version': sys.argv[1], 'gil': sys.argv[2], 'prefix': '/opt/python'}
p.write_text(json.dumps(v) + '\n')
PY
