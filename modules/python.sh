#!/usr/bin/env bash
set -euo pipefail
source /tmp/modules/sources.sh
source /tmp/modules/versions/python.env
# CPython 3.15 no longer falls back to its bundled C decimal implementation.
dnf "${dnf_options[@]}" -y install mpdecimal-devel
dnf "${dnf_options[@]}" clean all
rm -rf /var/cache/dnf
case "$PYTHON_VERSION" in
    3.14|"$PYTHON_314_VERSION") python_release=$PYTHON_314_VERSION; python_sha=$PYTHON_314_SHA256 ;;
    3.15|"$PYTHON_315_VERSION") python_release=$PYTHON_315_VERSION; python_sha=$PYTHON_315_SHA256 ;;
    *) echo "Unsupported Python version: $PYTHON_VERSION; choose a pinned release." >&2; exit 1 ;;
esac
configure_options=(--prefix=/opt/python --enable-shared --with-ensurepip=install)
case "$PYTHON_VARIANT" in
    gil) ;;
    nogil)
        if [[ ${BOOST_VERSION:-} == 1.90.0 ]]; then
            echo 'Boost 1.90.0 is supported only with GIL-enabled Python.' >&2; exit 1
        fi
        configure_options+=(--disable-gil) ;;
    *) echo "Unknown PYTHON_VARIANT: $PYTHON_VARIANT" >&2; exit 1 ;;
esac
task_dir=$(mktemp -d)
trap 'rm -rf "$task_dir"' EXIT
export PIP_CACHE_DIR="$task_dir/pip-cache"
fetch "Python-${python_release}.tar.xz" \
    "https://www.python.org/ftp/python/${python_release}/Python-${python_release}.tar.xz" "$python_sha"
tar -xJf "$task_dir/Python-${python_release}.tar.xz" -C "$task_dir"
cd "$task_dir/Python-${python_release}"
./configure "${configure_options[@]}"
make -j"${BUILD_JOBS}"
make install
echo /opt/python/lib > /etc/ld.so.conf.d/python.conf
ldconfig
ln -s python3 /opt/python/bin/python
ln -s pip3 /opt/python/bin/pip
/opt/python/bin/python3 -c 'import _decimal, _tkinter, _gdbm, _uuid, bz2, ctypes, curses, lzma, readline, sqlite3, ssl, compression.zstd'

mkdir "$task_dir/boost"
tar -xjf /opt/dev-environment/sources/boost.tar.bz2 -C "$task_dir/boost" --strip-components=1
cd "$task_dir/boost"
python_minor=${python_release%.*}
python_include=$(/opt/python/bin/python3 -c 'import sysconfig; print(sysconfig.get_path("include"))')
printf 'using python : %s : /opt/python/bin/python3 : %s : /opt/python/lib ;\n' \
    "$python_minor" "$python_include" > "$task_dir/user-config.jam"
./bootstrap.sh --prefix=/opt/boost --with-python=/opt/python/bin/python3 --with-libraries=python
./b2 --user-config="$task_dir/user-config.jam" -j"${BUILD_JOBS}" \
    --with-python python="$python_minor" variant=release link=shared threading=multi --layout=system install
ldconfig

python3 - "$python_release" "$PYTHON_VARIANT" <<'PY'
import json, sys
from pathlib import Path
p = Path('/etc/dev-environment/versions.json')
v = json.loads(p.read_text())
v['python'] = {'version': sys.argv[1], 'gil': sys.argv[2], 'prefix': '/opt/python'}
p.write_text(json.dumps(v) + '\n')
PY
