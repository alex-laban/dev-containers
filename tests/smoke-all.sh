#!/bin/sh
set -eu
sh /checks/smoke-python.sh 3.15.2 1 0.25.0
python3 - <<'PY'
from importlib.metadata import version
assert version("thrift") == "0.25.0"
assert version("ruff") == "0.17.7"
assert version("ty") == "1.4.0"
PY
test "$(gcc -dumpfullversion)" = 16.2.1
test "$(go version)" = 'go version go1.27.5 linux/amd64'
rustc --version | fgrep 'rustc 1.100.1 '
java -XshowSettings:properties -version 2>&1 | fgrep 'java.version = 25.0.5.1'
mvn --version | fgrep 'Apache Maven 3.10.3'
uv --version | fgrep 'uv 0.13.14'
cmake --version | fgrep 'cmake version 4.5.1'
case "$(ninja --version)" in 1.13.2*) ;; *) exit 1 ;; esac
ccache --version | fgrep 'ccache version 4.14.4'
rust-analyzer --version
rustfmt --version
cargo clippy --version
autoconf --version
automake --version
libtool --version
pkg-config --version
gdb --version
ld --version
bison --version | fgrep 'bison (GNU Bison) 3.8.2'

task_dir="$(mktemp -d)"
trap 'rm -rf "$task_dir"' EXIT
cd "$task_dir"

# Compile through Maven's compiler plugin and execute the result on JDK 25.
# This first-run check needs Maven Central (or the configured corporate mirror).
mkdir -p java/src/main/java
cat > java/pom.xml <<'XML'
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <groupId>image.smoke</groupId><artifactId>java-smoke</artifactId><version>1</version>
  <properties><maven.compiler.release>25</maven.compiler.release></properties>
</project>
XML
cat > java/src/main/java/Hello.java <<'JAVA'
public class Hello {
    public static void main(String[] args) { System.out.print("Java 25 OK"); }
}
JAVA
mvn -B -q -f java/pom.xml org.apache.maven.plugins:maven-compiler-plugin:3.14.1:compile
test "$(java -cp java/target/classes Hello)" = 'Java 25 OK'
echo 'Java 25 / Maven compile/run OK'

# No third-party modules: exercise Go's test runner and its native C compiler.
mkdir go
cat > go/go.mod <<'GO'
module image.local/smoke
go 1.27.0
GO
cat > go/bridge.go <<'GO'
package smoke
/* int add(int a, int b) { return a + b; } */
import "C"
func Add(a, b int) int { return int(C.add(C.int(a), C.int(b))) }
GO
cat > go/bridge_test.go <<'GO'
package smoke
import "testing"
func TestAdd(t *testing.T) {
    if Add(20, 22) != 42 { t.Fatal("CGO compiler/linker failed") }
}
GO
(cd go && CGO_ENABLED=1 GOPROXY=off go test ./...)
echo 'Go / CGO compile/link/test OK'

cargo new --bin --vcs none rust
cat > rust/src/main.rs <<'RUST'
fn add(a: i32, b: i32) -> i32 {
    a + b
}
fn main() {
    println!("Rust {}", add(20, 22));
}
#[test]
fn arithmetic() {
    assert_eq!(add(20, 22), 42);
}
RUST
cargo test --manifest-path rust/Cargo.toml --offline
cargo fmt --manifest-path rust/Cargo.toml --check
cargo clippy --manifest-path rust/Cargo.toml --offline -- -D warnings
test "$(cargo run --manifest-path rust/Cargo.toml --offline --quiet)" = 'Rust 42'
echo 'Rust / Cargo / rustfmt / Clippy OK'

mkdir cpp
cat > cpp/main.cpp <<'CPP'
#include <expected>
#include <iostream>
#include <string>
int main() {
    std::expected<int, std::string> value = 42;
    std::cout << "C++ " << value.value();
}
CPP
cat > cpp/CMakeLists.txt <<'CMAKE'
cmake_minimum_required(VERSION 3.20)
project(image_smoke LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
add_executable(hello main.cpp)
CMAKE
cmake -S cpp -B cpp/build -G Ninja -DCMAKE_BUILD_TYPE=Debug -DCMAKE_CXX_COMPILER_LAUNCHER=ccache
cmake --build cpp/build
test "$(cpp/build/hello)" = 'C++ 42'
# Read DWARF symbols without ptrace, which is unavailable under Rosetta emulation.
gdb -q -batch cpp/build/hello -ex 'info address main' -ex 'info line main'
g++ -std=c++23 -g -fsanitize=address,undefined cpp/main.cpp -o cpp/sanitized
test "$(ASAN_OPTIONS=detect_leaks=0 cpp/sanitized)" = 'C++ 42'
ccache --show-stats
echo 'GCC C++23 / CMake / Ninja / ccache / GDB symbols / sanitizers OK'

# Check the new compiler against the inherited CPython/Boost binary ABI.
extension_suffix="$(python3 -c 'import sysconfig; print(sysconfig.get_config_var("EXT_SUFFIX"))')"
g++ -std=c++23 -shared -fPIC /checks/boost-python.cpp \
    $(python3.15-config --includes --ldflags --embed) \
    -L/opt/boost/1.90.0/lib -lboost_python315 \
    -o "_boost_smoke${extension_suffix}"
python3 /checks/check-native-python.py "$task_dir"

mkdir autotools
cp cpp/main.cpp autotools/main.cpp
cat > autotools/configure.ac <<'AUTOCONF'
AC_INIT([image-smoke], [1])
AM_INIT_AUTOMAKE([foreign])
AC_PROG_CXX
AC_CONFIG_FILES([Makefile])
AC_OUTPUT
AUTOCONF
cat > autotools/Makefile.am <<'AUTOMAKE'
bin_PROGRAMS = hello
hello_SOURCES = main.cpp
AUTOMAKE
(cd autotools && autoreconf -fi && ./configure CXXFLAGS=-std=c++23 && make && test "$(./hello)" = 'C++ 42')
echo 'Autoconf / Automake / Make OK'

mkdir generated
cat > schema.thrift <<'THRIFT'
namespace cpp image_smoke
struct Record { 1: required i32 value }
THRIFT
thrift --gen cpp -out generated schema.thrift
cat > thrift-smoke.cpp <<'CPP'
#include "generated/schema_types.h"
#include <thrift/protocol/TCompactProtocol.h>
#include <thrift/transport/TBufferTransports.h>
#include <cassert>
#include <memory>
int main() {
    auto buffer = std::make_shared<apache::thrift::transport::TMemoryBuffer>();
    apache::thrift::protocol::TCompactProtocol protocol(buffer);
    image_smoke::Record input;
    input.__set_value(42);
    input.write(&protocol);
    image_smoke::Record output;
    output.read(&protocol);
    assert(output.value == 42);
}
CPP
g++ -std=c++23 thrift-smoke.cpp generated/schema_types.cpp $(pkg-config --cflags --libs thrift) -o thrift-smoke
./thrift-smoke
echo 'Thrift 0.25 C++ compile/link/Compact round trip OK'
echo 'All dev-all checks passed'
