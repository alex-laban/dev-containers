"""Check the runtime shared libraries and optionally a compiled Boost fixture."""

import ctypes
import ctypes.util
from pathlib import Path
import subprocess
import sys
import sysconfig

assert sysconfig.get_config_var("Py_ENABLE_SHARED") == 1
python_library = Path(sysconfig.get_config_var("LIBDIR")) / sysconfig.get_config_var(
    "LDLIBRARY"
)
ctypes.CDLL(str(python_library))

for name in (
    "xml2", "z", "lzma", "lapack", "blas", "gfortran", "quadmath",
    "stdc++", "gcc_s", "icui18n", "icuuc",
):
    library = ctypes.util.find_library(name)
    assert library, f"Missing library: {name}"
    ctypes.CDLL(library)

boost_dir = Path("/opt/boost/1.90.0/lib")
python_tag = f"{sys.version_info.major}{sys.version_info.minor}"
for component in (
    "program_options", f"python{python_tag}", "thread", "regex", "graph",
    "serialization", "atomic", "chrono", "date_time", "container",
):
    library = boost_dir / f"libboost_{component}.so.1.90.0"
    assert library.is_file(), library
    ctypes.CDLL(library.name)
    result = subprocess.run(
        ["ldd", str(library)], capture_output=True, text=True, check=True
    )
    assert "not found" not in result.stdout, result.stdout

if len(sys.argv) > 1:
    sys.path.insert(0, sys.argv[1])
    import _boost_smoke

    assert _boost_smoke.add(20, 22) == 42
    counter = _boost_smoke.Counter(40)
    assert counter.increment() == 41
    assert counter.increment() == 42
    # Boost.Python 1.90 uses legacy module initialization and requires the GIL.
    assert sys._is_gil_enabled()
    print("Boost.Python extension import/calls OK")

print("Shared Python, Boost 1.90.0, BLAS/LAPACK and system libraries OK")
