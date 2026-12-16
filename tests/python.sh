#!/usr/bin/env bash
# Run as dev with --network none and tests mounted read-only at /checks.
set -euo pipefail
bash /checks/base.sh
task_dir=$(mktemp -d)
trap 'rm -rf "$task_dir"' EXIT
cp -a /checks/fixtures/python-native/. "$task_dir/"
cd "$task_dir"

python - <<'PY'
import _decimal, _uuid, bz2, ctypes, ctypes.util, curses, dbm.gnu, hashlib, json, lzma, pathlib, readline, sqlite3, ssl, sys, sysconfig, tkinter, venv
import compression.zstd
versions = json.loads(pathlib.Path('/etc/dev-environment/versions.json').read_text())
v = versions['python']
assert sys.version.split()[0] == v['version']
assert bool(sysconfig.get_config_var('Py_GIL_DISABLED')) == (v['gil'] == 'nogil')
assert sys._is_gil_enabled() == (v['gil'] == 'gil')
for library in ('libstdc++.so.6', 'libgcc_s.so.1', 'libgfortran.so.5', 'libblas.so.3', 'liblapack.so.3', 'libxml2.so.2', 'libpthread.so.0', 'libm.so.6', 'libc.so.6', 'libz.so.1', 'libexpat.so.1'):
    ctypes.CDLL(library)
ctypes.CDLL(sysconfig.get_config_var('LDLIBRARY'))
icu_library = ctypes.util.find_library('icui18n')
assert icu_library, 'ICU shared library was not found'
ctypes.CDLL(icu_library)
for component in ('program_options', 'thread', 'regex', 'graph', 'serialization', 'atomic', 'chrono', 'date_time'):
    ctypes.CDLL(f'libboost_{component}.so.{versions["boost"]}')
ctypes.CDLL(f'libboost_python{sys.version_info.major}{sys.version_info.minor}.so.{versions["boost"]}')
if versions['boost'] == '1.90.0':
    ctypes.CDLL('libboost_container.so.1.90.0')
if sysconfig.get_platform().endswith('x86_64'):
    ctypes.CDLL('libquadmath.so.0')
PY

# The installed build tools have the selected Python ABI, but are isolated.
python-tools -c 'import sys; assert sys.prefix == "/opt/python-tools", sys.prefix'
python-tools -m build --wheel --no-isolation
python-tools -m auditwheel show dist/*.whl
uv venv --offline --python /opt/python/bin/python3 .venv
uv pip install --offline --python .venv/bin/python --no-deps dist/*.whl
.venv/bin/python - <<'PY'
import importlib.util, native_fixture, sys, sysconfig
from concurrent.futures import ThreadPoolExecutor
assert native_fixture.add(19, 23) == 42
assert native_fixture.parse_number('42') == 42
with ThreadPoolExecutor(max_workers=4) as executor:
    assert list(executor.map(lambda n: native_fixture.add(n, 1), range(1000))) == list(range(1, 1001))
assert sys._is_gil_enabled() != bool(sysconfig.get_config_var('Py_GIL_DISABLED'))
for package in ('pytest', 'IPython', 'thrift'):
    assert importlib.util.find_spec(package) is None, package
PY
# Activation must not find interpreter-bound fallbacks from the image.
source .venv/bin/activate
for command in pytest mypy ipython coverage cython pip-audit pyproject-build auditwheel; do
    if command -v "$command" >/dev/null; then
        printf 'Unexpected image fallback in project PATH: %s\n' "$command" >&2
        exit 1
    fi
done
if python -m pytest --version >/dev/null 2>&1; then
    echo 'Undeclared project pytest unexpectedly imported.' >&2
    exit 1
fi
if pip --version >/dev/null 2>&1 || pip3 --version >/dev/null 2>&1; then
    echo 'Unseeded project venv unexpectedly fell back to image pip.' >&2
    exit 1
fi

ldd .venv/lib/python*/site-packages/native_fixture*.so > native-libraries.txt
if rg -q 'not found' native-libraries.txt; then
    cat native-libraries.txt >&2
    exit 1
fi
rg 'libboost_python' native-libraries.txt
rg 'libpython3' native-libraries.txt
rg 'libboost_program_options' native-libraries.txt

printf 'from native_fixture import add\ndef test_add():\n    assert add(20, 22) == 42\n' > test_native.py
# Install the fixture's declared test group into the project venv, using the
# hash-locked wheel set prepared at image build time. No PYTHONPATH overrides.
uv pip compile --group test --offline --no-index --generate-hashes \
    --find-links /opt/dev-environment/wheels/project-tests -o requirements-test.lock
uv pip install --offline --python .venv/bin/python --no-index --require-hashes \
    --find-links /opt/dev-environment/wheels/project-tests \
    -r requirements-test.lock
test "$(command -v pytest)" = "$task_dir/.venv/bin/pytest"
python -m pytest -q test_native.py
deactivate
printf 'value: int = 42\n' > typed.py
ruff check typed.py
ruff format --check typed.py
python-tools -m mypy typed.py
ty check typed.py
python-tools -m IPython --quick -c 'assert 20 + 22 == 42'

thrift --gen cpp message.thrift
g++ -std=c++17 -Igen-cpp gen-cpp/message_types.cpp thrift.cpp $(pkg-config --cflags --libs thrift) -o thrift-fixture
./thrift-fixture
thrift --gen py message.thrift
(
cd gen-py
python-tools - <<'PY'
from fixture.ttypes import Message
from thrift.protocol import TCompactProtocol
from thrift.transport import TTransport
import sys, sysconfig
buffer = TTransport.TMemoryBuffer()
Message(number=42, text='offline').write(TCompactProtocol.TCompactProtocol(buffer))
result = Message()
result.read(TCompactProtocol.TCompactProtocol(TTransport.TMemoryBuffer(buffer.getvalue())))
assert result.number == 42 and result.text == 'offline'
assert sys._is_gil_enabled() != bool(sysconfig.get_config_var('Py_GIL_DISABLED'))
PY
)
printf 'Python native wheel, isolation, GIL and Thrift checks passed (%s).\n' "$(python -VV)"
