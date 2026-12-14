import sysconfig
from setuptools import Extension, setup

suffix = f"{sysconfig.get_python_version().replace('.', '')}"
setup(ext_modules=[Extension(
    'native_fixture', ['native.cpp'], language='c++',
    include_dirs=['/opt/boost/include'],
    # Boost 1.93 gates its variadic module/no-GIL declaration on this macro.
    define_macros=[('HAS_CXX11', '1')],
    library_dirs=['/opt/boost/lib', '/opt/python/lib'],
    libraries=[f'boost_python{suffix}', f'python{sysconfig.get_python_version()}{sysconfig.get_config_var("ABIFLAGS")}'],
    extra_compile_args=['-std=c++17'],
)])
