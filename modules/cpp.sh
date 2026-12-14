#!/usr/bin/env bash
# Native wheel build toolchain and shared libraries; reusable by dev-cpp/dev-all.
set -euo pipefail
source /tmp/modules/sources.sh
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
boost_version=1.93.0
thrift_version=0.25.0
fetch boost_1_93_0.tar.bz2 \
    https://archives.boost.io/release/1.93.0/source/boost_1_93_0.tar.bz2 \
    f398a9271c363c7a6bb51f57734db9226dd8a89be2bad6792ba906c9e5b0febb
tar -xjf "$task_dir/boost_1_93_0.tar.bz2" -C "$task_dir"
cd "$task_dir/boost_1_93_0"
./bootstrap.sh --prefix=/opt/boost --without-libraries=python,mpi,graph_parallel
./b2 -j"${BUILD_JOBS}" variant=release link=shared threading=multi --layout=system install
# Keep the verified source archive for the ABI-specific Boost.Python build.
install -D -m 0644 "$task_dir/boost_1_93_0.tar.bz2" /opt/dev-environment/sources/boost_1_93_0.tar.bz2
echo /opt/boost/lib > /etc/ld.so.conf.d/boost.conf
ldconfig

fetch "thrift-${thrift_version}.tar.gz" \
    "https://downloads.apache.org/thrift/${thrift_version}/thrift-${thrift_version}.tar.gz" \
    66da4707214c54c94bac082103dc67adaf9e08925662700f269170a7b534b214
tar -xzf "$task_dir/thrift-${thrift_version}.tar.gz" -C "$task_dir"
install -m 0644 "$task_dir/thrift-${thrift_version}.tar.gz" /opt/dev-environment/sources/
cmake -S "$task_dir/thrift-${thrift_version}" -B "$task_dir/thrift-build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr/local \
    -DBUILD_SHARED_LIBS=ON -DBUILD_TESTING=OFF -DBUILD_TUTORIALS=OFF \
    -DWITH_CPP=ON -DWITH_C_GLIB=OFF -DWITH_JAVA=OFF -DWITH_KOTLIN=OFF \
    -DWITH_JAVASCRIPT=OFF -DWITH_NODEJS=OFF -DWITH_PYTHON=OFF \
    -DBOOST_ROOT=/opt/boost -DCMAKE_PREFIX_PATH=/opt/boost
cmake --build "$task_dir/thrift-build" --parallel "${BUILD_JOBS}"
cmake --install "$task_dir/thrift-build"
printf '/usr/local/lib\n/usr/local/lib64\n' > /etc/ld.so.conf.d/local.conf
ldconfig

python3 - "$boost_version" "$thrift_version" <<'PY'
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
