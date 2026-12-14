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
v = json.loads(pathlib.Path('/etc/dev-environment/versions.json').read_text())['python']
assert sys.version.split()[0] == v['version']
assert bool(sysconfig.get_config_var('Py_GIL_DISABLED')) == (v['gil'] == 'nogil')
assert sys._is_gil_enabled() == (v['gil'] == 'gil')
for library in ('libstdc++.so.6', 'libgcc_s.so.1', 'libgfortran.so.5', 'libblas.so.3', 'liblapack.so.3', 'libxml2.so.2'):
    ctypes.CDLL(library)
ctypes.CDLL(sysconfig.get_config_var('LDLIBRARY'))
icu_library = ctypes.util.find_library('icui18n')
assert icu_library, 'ICU shared library was not found'
ctypes.CDLL(icu_library)
for component in ('program_options', 'thread', 'regex', 'graph', 'serialization', 'atomic', 'chrono', 'date_time'):
    ctypes.CDLL(f'libboost_{component}.so')
if sysconfig.get_platform().endswith('x86_64'):
    ctypes.CDLL('libquadmath.so.0')
PY

# The installed build tools have the selected Python ABI, but are isolated.
python-tools -c 'import sys; assert sys.prefix == "/opt/python-tools", sys.prefix'
python-tools -m build --wheel --no-isolation
auditwheel show dist/*.whl
uv venv --offline --python /opt/python/bin/python3 .venv
uv pip install --offline --python .venv/bin/python --no-deps dist/*.whl
.venv/bin/python - <<'PY'
import importlib.util, native_fixture, sys, sysconfig
from concurrent.futures import ThreadPoolExecutor
assert native_fixture.add(19, 23) == 42
with ThreadPoolExecutor(max_workers=4) as executor:
    assert list(executor.map(lambda n: native_fixture.add(n, 1), range(1000))) == list(range(1, 1001))
assert sys._is_gil_enabled() != bool(sysconfig.get_config_var('Py_GIL_DISABLED'))
for package in ('pytest', 'IPython', 'thrift'):
    assert importlib.util.find_spec(package) is None, package
PY
ldd .venv/lib/python*/site-packages/native_fixture*.so > native-libraries.txt
! rg 'not found' native-libraries.txt
rg 'libboost_python' native-libraries.txt
rg 'libpython3' native-libraries.txt

printf 'from native_fixture import add\ndef test_add():\n    assert add(20, 22) == 42\n' > test_native.py
PYTHONPATH="$task_dir/.venv/lib/$(python -c 'import sys; print(f"python{sys.version_info.major}.{sys.version_info.minor}{sys.abiflags}")')/site-packages" pytest -q test_native.py
printf 'value: int = 42\n' > typed.py
ruff check typed.py
ruff format --check typed.py
mypy typed.py
ty check typed.py
ipython --quick -c 'assert 20 + 22 == 42'

thrift --gen cpp message.thrift
g++ -std=c++17 -Igen-cpp gen-cpp/message_types.cpp thrift.cpp $(pkg-config --cflags --libs thrift) -o thrift-fixture
./thrift-fixture
thrift --gen py message.thrift
PYTHONPATH="$task_dir/gen-py" python-tools - <<'PY'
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
printf 'Python native wheel, isolation, GIL and Thrift checks passed (%s).\n' "$(python -VV)"
