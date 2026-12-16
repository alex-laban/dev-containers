"""Write the required base inventory from commands and installed RPMs."""

import json
from pathlib import Path
import shutil
import subprocess


def run(*args):
    return subprocess.check_output(args, text=True).strip()


# Grouped commands double as the required executable check for this image.
groups = {
    "Shell": "sh bash zsh tmux fzf bat eza zoxide",
    "Files and text": "cat cp mv rm mkdir chmod chown find xargs grep sed awk rg fd diff patch dos2unix iconv xxd file which tree less man vim nano rsync ps pgrep lsof ncdu inotifywait",
    "Archives": "tar gzip bzip2 xz zstd zip unzip 7z",
    "Git and network": "git git-lfs ssh scp curl wget openssl ip ping dig nslookup host nc",
    "Container clients": "docker",
    "Process management": "tini",
}
installed = json.loads(Path('/etc/dev-environment/versions.json').read_text())
external_versions = installed['external_tools']
if 'boost' in installed:
    groups['C++ build and debug'] = 'gcc g++ clang clang++ clang-tidy clang-format make cmake ninja meson autoconf automake libtool pkg-config ccache gdb lldb cppcheck valgrind objdump readelf nm strings ldd strace ltrace patchelf'
    groups['Thrift'] = 'thrift'
if 'python' in installed:
    python_version = installed['python']['version']
    for command in ('python', 'python3', 'python-tools'):
        external_versions[command] = python_version
    pip_version = run('/opt/python/bin/python3', '-c', 'import importlib.metadata; print(importlib.metadata.version("pip"))')
    external_versions.update(pip=pip_version, pip3=pip_version)
    python_commands = {
        'ruff': 'ruff', 'ty': 'ty', 'mypy': 'mypy', 'pytest': 'pytest',
        'coverage': 'coverage', 'ipython': 'ipython', 'pyproject-build': 'build',
        'twine': 'twine', 'pre-commit': 'pre-commit', 'tox': 'tox', 'nox': 'nox',
        'pip-audit': 'pip-audit', 'auditwheel': 'auditwheel', 'cython': 'cython',
    }
    for command, package in python_commands.items():
        external_versions[command] = installed['python_packages'][package]
    groups['Python development'] = 'python python3 python-tools pip pip3 uv uvx ' + ' '.join(python_commands)
tools = []
for group, commands in groups.items():
    for command in commands.split():
        path = shutil.which(command)
        on_path = path is not None
        if path is None and 'python' in installed and command in python_commands:
            path = f'/opt/python-tools/bin/{command}'
        if not path:
            raise SystemExit(f"Required command is missing: {command}")
        if not Path(path).is_file():
            raise SystemExit(f"Required command is missing: {path}")
        version = external_versions.get(command)
        tool = {"name": command, "command": command if on_path else path, "path": path,
                "version": version, "group": group, "on_path": on_path}
        if version is None:
            package, version = run("rpm", "-qf", "--qf", "%{NAME}\t%{VERSION}-%{RELEASE}", path).split("\t")
            tool.update(package=package, version=version)
        tools.append(tool)

# Docker discovers these RPM-owned plugins outside PATH.
for plugin in ('compose', 'buildx'):
    name = f'docker-{plugin}'
    package = f'{name}-plugin'
    paths = [p for p in run('rpm', '-ql', package).splitlines()
             if Path(p).name == name and Path(p).is_file()]
    if len(paths) != 1:
        raise SystemExit(f'Required Docker plugin is missing or ambiguous: {name}: {paths}')
    version = run('rpm', '-q', '--qf', '%{VERSION}-%{RELEASE}', package)
    tools.append({'name': name, 'command': paths[0], 'path': paths[0],
                  'version': version, 'package': package,
                  'group': 'Container clients', 'on_path': False})

packages = sorted(run("rpm", "-qa", "--qf", "%{NAME}-%{EPOCHNUM}:%{VERSION}-%{RELEASE}.%{ARCH}\n").splitlines())
versions = {
    **installed,
    "os": run("cat", "/etc/almalinux-release"),
    "architecture": run("uname", "-m"),
    "rpm_packages": packages,
    "external_tools": external_versions,
    "shell_revisions": installed['shell_revisions'],
    "rpm_reproducibility": "Installed NEVRAs recorded; connected RPM repositories remain mutable until an archived package set is supplied.",
}
if 'python' in installed:
    versions['shared_libraries'] = sorted(str(p) for directory in
        ('/opt/python/lib', '/opt/boost/lib', '/usr/local/lib', '/usr/local/lib64')
        for p in Path(directory).glob('*.so*'))
output = Path("/etc/dev-environment")
for name, value in (("tools.json", tools), ("versions.json", versions)):
    (output / name).write_text(json.dumps(value, indent=2) + "\n")

examples = {
    "Shell": "`tmux new -s work`; `eza -la`; `zoxide query .`",
    "Files and text": "`rg pattern .`; `fd filename`; `file input`; `rsync -a source/ target/`",
    "Archives": "`tar -tf archive.tar`; `7z l archive.7z`; `zstd -d input.zst`",
    "Git and network": "`git status`; `git lfs env`; `curl -I https://example.com`; `dig example.com`",
    "Container clients": "`docker --version`; `docker compose config`; `docker buildx version`. External daemon access requires explicit endpoint/socket and group configuration; see the opt-in Docker Dev Container example.",
    "Process management": "`ps -ef`; `tini -- command`",
    "C++ build and debug": "`cmake -S . -B build -G Ninja`; `cmake --build build`; `gdb ./build/program`",
    "Thrift": "`thrift --gen py schema.thrift`; `thrift --gen cpp schema.thrift`",
    "Python development": "`uv venv --python /opt/python/bin/python3 .venv`; `ruff check .`; `python-tools -m build --no-isolation`; `python-tools -m auditwheel show dist/*.whl`. Projects install their declared test tools, then use `.venv/bin/python -m pytest`.",
}
lines = ["# Development environment capabilities", "", "Installed tools work independently of project dependencies.", ""]
for group, commands in groups.items():
    lines.extend((f"## {group}", "", commands, "", examples[group], ""))
lines.extend(("See `tools.json` for executable paths and `versions.json` for installed component versions.", ""))
if 'python' in installed:
    lines.extend(("Python: `/opt/python/bin/python3`. Supplied dev tools: `python-tools` (`/opt/python-tools`).",
                  "Only uv/uvx, Ruff, ty, pre-commit, tox, nox and Twine are exposed globally. Other supplied Python CLIs have explicit paths in `tools.json`.",
                  "Use a project venv with declared dependencies; the supplied tools are not its dependency contract.",
                  "Boost headers/libraries: `/opt/boost`; shared-library paths are listed in `versions.json`.", ""))
(output / "capabilities.md").write_text("\n".join(lines))
