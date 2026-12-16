import sysconfig
from pathlib import Path
from setuptools import Extension, setup

suffix = f"{sysconfig.get_python_version().replace('.', '')}"
libraries = ['boost_program_options', f'boost_python{suffix}',
             f'python{sysconfig.get_python_version()}{sysconfig.get_config_var("ABIFLAGS")}']
# Boost 1.90 PMR uses a shared library; 1.93 implements it in headers.
if Path('/opt/boost/lib/libboost_container.so').is_file():
    libraries.append('boost_container')
setup(ext_modules=[Extension(
    'native_fixture', ['native.cpp'], language='c++',
    include_dirs=['/opt/boost/include'],
    # Enable the variadic module/no-GIL API where supported by Boost.
    define_macros=[('HAS_CXX11', '1')],
    library_dirs=['/opt/boost/lib', '/opt/python/lib'],
    libraries=libraries,
    extra_compile_args=['-std=c++17'],
)])
