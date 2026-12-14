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
    "Process management": "tini",
}
installed = json.loads(Path('/etc/dev-environment/versions.json').read_text())
external_versions = installed['external_tools']
tools = []
for group, commands in groups.items():
    for command in commands.split():
        path = shutil.which(command)
        if not path:
            raise SystemExit(f"Required command is missing: {command}")
        version = external_versions.get(command)
        tool = {"name": command, "command": command, "path": path, "version": version, "group": group}
        if version is None:
            package, version = run("rpm", "-qf", "--qf", "%{NAME}\t%{VERSION}-%{RELEASE}", path).split("\t")
            tool.update(package=package, version=version)
        tools.append(tool)

packages = sorted(run("rpm", "-qa", "--qf", "%{NAME}-%{EPOCHNUM}:%{VERSION}-%{RELEASE}.%{ARCH}\n").splitlines())
versions = {
    "os": run("cat", "/etc/almalinux-release"),
    "architecture": run("uname", "-m"),
    "rpm_packages": packages,
    "external_tools": external_versions,
    "shell_revisions": installed['shell_revisions'],
    "rpm_reproducibility": "Installed NEVRAs recorded; connected RPM repositories remain mutable until an archived package set is supplied.",
}
output = Path("/etc/dev-environment")
for name, value in (("tools.json", tools), ("versions.json", versions)):
    (output / name).write_text(json.dumps(value, indent=2) + "\n")

examples = {
    "Shell": "`tmux new -s work`; `eza -la`; `zoxide query .`",
    "Files and text": "`rg pattern .`; `fd filename`; `file input`; `rsync -a source/ target/`",
    "Archives": "`tar -tf archive.tar`; `7z l archive.7z`; `zstd -d input.zst`",
    "Git and network": "`git status`; `git lfs env`; `curl -I https://example.com`; `dig example.com`",
    "Process management": "`ps -ef`; `tini -- command`",
}
lines = ["# Development environment capabilities", "", "Installed tools work independently of project dependencies.", ""]
for group, commands in groups.items():
    lines.extend((f"## {group}", "", commands, "", examples[group], ""))
lines.extend(("See `tools.json` for executable paths and `versions.json` for installed component versions.", ""))
(output / "capabilities.md").write_text("\n".join(lines))
