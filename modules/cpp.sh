#!/usr/bin/env bash
# Native wheel build toolchain and shared libraries; reusable by dev-cpp/dev-all.
set -euo pipefail
source /tmp/modules/sources.sh
requested_boost=${BOOST_VERSION:-}
source /tmp/modules/versions/cpp.env
case "$requested_boost" in
    ""|"$BOOST_VERSION") ;;
    "$BOOST_190_VERSION") BOOST_VERSION=$BOOST_190_VERSION; BOOST_SHA256=$BOOST_190_SHA256 ;;
    *) echo "Unsupported Boost version: $requested_boost; choose a pinned release." >&2; exit 1 ;;
esac
dnf "${dnf_options[@]}" -y install \
    gcc gcc-c++ gcc-gfortran clang clang-tools-extra llvm lldb \
    make cmake ninja-build meson autoconf automake libtool pkgconf-pkg-config \
    ccache gdb cppcheck valgrind binutils strace ltrace bison flex \
    libasan libubsan libatomic libtsan \
    openssl-devel bzip2-devel libffi-devel zlib-devel xz-devel libzstd-devel \
    readline-devel sqlite-devel ncurses-devel gdbm-devel libuuid-devel tk-devel \
    libicu-devel libxml2-devel blas-devel lapack-devel libevent-devel
if [[ ${TARGETARCH} == amd64 ]]; then
    dnf "${dnf_options[@]}" -y install libquadmath
fi

task_dir=$(mktemp -d)
trap 'rm -rf "$task_dir"' EXIT
boost_archive="boost_${BOOST_VERSION//./_}.tar.bz2"
fetch "$boost_archive" \
    "https://archives.boost.io/release/${BOOST_VERSION}/source/${boost_archive}" "$BOOST_SHA256"
mkdir "$task_dir/boost"
tar -xjf "$task_dir/$boost_archive" -C "$task_dir/boost" --strip-components=1
cd "$task_dir/boost"
./bootstrap.sh --prefix=/opt/boost --without-libraries=python,mpi,graph_parallel
./b2 -j"${BUILD_JOBS}" variant=release link=shared threading=multi --layout=system install
# Keep the verified source archive for the ABI-specific Boost.Python build.
install -D -m 0644 "$task_dir/$boost_archive" /opt/dev-environment/sources/boost.tar.bz2
echo /opt/boost/lib > /etc/ld.so.conf.d/boost.conf
ldconfig

fetch "thrift-${THRIFT_VERSION}.tar.gz" \
    "https://archive.apache.org/dist/thrift/${THRIFT_VERSION}/thrift-${THRIFT_VERSION}.tar.gz" "$THRIFT_SHA256"
tar -xzf "$task_dir/thrift-${THRIFT_VERSION}.tar.gz" -C "$task_dir"
install -m 0644 "$task_dir/thrift-${THRIFT_VERSION}.tar.gz" /opt/dev-environment/sources/thrift.tar.gz
cmake -S "$task_dir/thrift-${THRIFT_VERSION}" -B "$task_dir/thrift-build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr/local \
    -DBUILD_SHARED_LIBS=ON -DBUILD_TESTING=OFF -DBUILD_TUTORIALS=OFF \
    -DWITH_CPP=ON -DWITH_C_GLIB=OFF -DWITH_JAVA=OFF -DWITH_KOTLIN=OFF \
    -DWITH_JAVASCRIPT=OFF -DWITH_NODEJS=OFF -DWITH_PYTHON=OFF \
    -DBOOST_ROOT=/opt/boost -DCMAKE_PREFIX_PATH=/opt/boost
cmake --build "$task_dir/thrift-build" --parallel "${BUILD_JOBS}"
cmake --install "$task_dir/thrift-build"
printf '/usr/local/lib\n/usr/local/lib64\n' > /etc/ld.so.conf.d/local.conf
ldconfig

python3 - "$BOOST_VERSION" "$THRIFT_VERSION" <<'PY'
import json, sys
from pathlib import Path
p = Path('/etc/dev-environment/versions.json')
v = json.loads(p.read_text())
v['boost'] = sys.argv[1]
v['external_tools']['thrift'] = sys.argv[2]
p.write_text(json.dumps(v) + '\n')
PY
dnf "${dnf_options[@]}" clean all
rm -rf /var/cache/dnf
