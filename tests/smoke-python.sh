#!/bin/sh
set -eu
expected_version="$1"
expected_gil="$2"
expected_thrift="${3:-0.22.0}"
test "$(id -u)" != 0
test "$(uname -m)" = x86_64
test -w "$UV_PROJECT_ENVIRONMENT/bin"
docker info --format '{{.OSType}}' | fgrep -x linux
docker compose version

python3 - "$expected_version" "$expected_gil" <<'PY'
import sys
import ctypes, ssl, sqlite3, lzma, bz2, readline, _decimal, uuid
import coverage.tracer, grimp
assert sys.version.split()[0] == sys.argv[1], sys.version
assert sys._is_gil_enabled() == bool(int(sys.argv[2])), sys.version
assert sys.prefix == sys.base_prefix, (sys.prefix, sys.base_prefix)
print(sys.version)
PY
python3 /checks/check-native-python.py

task_dir="$(mktemp -d)"
trap 'rm -rf "$task_dir"' EXIT
cd "$task_dir"
mkdir -p src/image_smoke tests generated
cat > pyproject.toml <<'TOML'
[project]
name = "image-smoke"
version = "0.1.0"
requires-python = ">=3.14,<3.16"
dependencies = []

[build-system]
requires = ["hatchling==1.33.0", "editables==0.6"]
build-backend = "hatchling.build"
TOML
cat > src/image_smoke/__init__.py <<'PY'
def add(left: int, right: int) -> int:
    return left + right
PY
cat > tests/test_sample.py <<'PY'
from image_smoke import add


def test_add() -> None:
    assert add(2, 3) == 5
PY

# Exercise WDW's no-venv workflow without network access or deleting image tools.
uv lock --offline
uv sync --locked --inexact --offline --no-build-isolation
test ! -d .venv
uv run --offline ruff check src tests
uv run --offline ty check src
uv run --offline pytest -q
uv run --offline coverage run --source=image_smoke -m pytest -q
uv run --offline coverage report --fail-under=100
uv build --wheel --offline --no-build-isolation
python3 -m pip --version
just --version
prek --version
lint-imports --version
node --version
httpyac --version

cat > schema.thrift <<'THRIFT'
namespace py image_rpc
struct Record { 1: required i32 value }
THRIFT
test "$(thrift --version)" = "Thrift version $expected_thrift"
thrift --gen py -out generated schema.thrift
PYTHONPATH="$task_dir/generated" python3 - "$expected_gil" <<'PY'
import sys
from image_rpc.ttypes import Record
from thrift.protocol import TBinaryProtocol, TCompactProtocol
from thrift.transport import TTransport
for protocol in (TBinaryProtocol.TBinaryProtocol, TCompactProtocol.TCompactProtocol):
    buffer = TTransport.TMemoryBuffer()
    Record(value=42).write(protocol(buffer))
    result = Record()
    result.read(protocol(TTransport.TMemoryBuffer(buffer.getvalue())))
    assert result.value == 42
assert sys._is_gil_enabled() == bool(int(sys.argv[1]))
print("Thrift Binary/Compact OK; GIL:", sys._is_gil_enabled())
PY
