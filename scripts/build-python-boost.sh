#!/bin/sh
# Build the wheel's Boost ABI separately for each CPython interpreter.
set -eu
python_prefix="$1"
build_jobs="$2"
boost_version=1.90.0
boost_sha256=49551aff3b22cbc5c5a9ed3dbc92f0e23ea50a0f7325b0d198b705e8ee3fc305
boost_prefix="/opt/boost/$boost_version"
python="$python_prefix/bin/python3"
python_version="$("$python" -c 'import sys; print("%s.%s" % sys.version_info[:2])')"
python_tag="$("$python" -c 'import sys; print("%s%s" % sys.version_info[:2])')"
python_include="$("$python" -c 'import sysconfig; print(sysconfig.get_path("include"))')"
python_library="$("$python" -c 'import sysconfig; print(sysconfig.get_config_var("LDVERSION"))')"
module_suffix="$("$python" -c 'import sysconfig; print(sysconfig.get_config_var("EXT_SUFFIX"))')"

curl -fsSL "https://archives.boost.io/release/$boost_version/source/boost_1_90_0.tar.bz2" \
    -o /tmp/boost.tar.bz2
echo "$boost_sha256  /tmp/boost.tar.bz2" | sha256sum -c -
tar -xjf /tmp/boost.tar.bz2 -C /tmp
cd /tmp/boost_1_90_0
./bootstrap.sh --with-toolset=gcc --with-python="$python" --with-python-root="$python_prefix"
printf 'using python : %s : %s : %s : %s/lib ;\n' \
    "$python_version" "$python" "$python_include" "$python_prefix" > /tmp/boost-user-config.jam
./b2 -j"$build_jobs" --user-config=/tmp/boost-user-config.jam \
    --prefix="$boost_prefix" --libdir="$boost_prefix/lib" --layout=system \
    --with-atomic --with-chrono --with-container --with-date_time --with-graph \
    --with-program_options --with-python --with-regex --with-serialization --with-thread \
    toolset=gcc variant=release threading=multi link=shared runtime-link=shared \
    cxxstd=14 python="$python_version" -sICU_PATH=/usr install

# Reproduce a wheel linked to both Boost.Python and shared libpython. The final
# image imports this fixture through a temporary BuildKit mount, then discards it.
mkdir -p /opt/native-smoke
g++ -std=c++14 -shared -fPIC \
    -I"$python_include" -I"$boost_prefix/include" \
    /opt/build-boost/boost-python.cpp \
    -L"$boost_prefix/lib" -l"boost_python$python_tag" \
    -L"$python_prefix/lib" -l"python$python_library" \
    -o "/opt/native-smoke/_boost_smoke$module_suffix"
rm -rf /tmp/boost_1_90_0 /tmp/boost.tar.bz2 /tmp/boost-user-config.jam
