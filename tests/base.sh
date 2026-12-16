#!/usr/bin/env bash
# Executed inside dev-base as its default user, with --network none.
set -euo pipefail
test "$(id -u)" -ne 0
test "$HOME" = /local
test "$(pwd)" = /work
test -w /local
test -w /work
test ! -S /var/run/docker.sock
test "$(bash -c 'printf ready')" = ready
test "$(zsh -c 'printf ready')" = ready
shell_output=$(zsh -ic '[[ $ZSH_THEME == ys && -n $PROMPT && $+functions[_zsh_highlight] == 1 && $+functions[_zsh_autosuggest_start] == 1 ]] && [[ -z $(compaudit) ]] && printf shell-ready' 2>&1) || {
    printf '%s\n' "$shell_output" >&2; exit 1;
}
if [[ "$shell_output" != shell-ready ]]; then
    printf 'Unexpected shell output: %s\n' "$shell_output" >&2
    exit 1
fi

python3 - <<'PY'
import json
from pathlib import Path
import re
import shutil
import subprocess
root = Path('/etc/dev-environment')
versions = json.loads((root / 'versions.json').read_text())
for tool in json.loads((root / 'tools.json').read_text()):
    assert shutil.which(tool['command']) == tool['path'], tool
    assert re.fullmatch(r'[0-9][0-9A-Za-z.+:~_-]*', tool['version']), tool
    if tool['name'] in versions['external_tools']:
        assert tool['version'] == versions['external_tools'][tool['name']], tool
        banner = subprocess.check_output([tool['path'], '--version'], text=True, stderr=subprocess.STDOUT)
        assert re.search(rf'(?<![\w.])v?{re.escape(tool["version"])}(?![\w.])', banner), tool
    else:
        actual = subprocess.check_output(['rpm', '-qf', '--qf', '%{NAME}\t%{VERSION}-%{RELEASE}', tool['path']], text=True)
        assert actual == f"{tool['package']}\t{tool['version']}", tool
assert versions['rpm_packages']
assert len(versions['shell_revisions']) == 3
assert (root / 'capabilities.md').stat().st_size > 0
docker = versions['docker']
assert re.search(rf'\b{re.escape(docker["client"])}\b', subprocess.check_output(['docker', '--version'], text=True))
assert subprocess.check_output(['docker', 'compose', 'version', '--short'], text=True).strip().lstrip('v') == docker['compose']
assert re.search(rf'\bv?{re.escape(docker["buildx"])}\b', subprocess.check_output(['docker', 'buildx', 'version'], text=True))
assert shutil.which('dockerd') is None
PY

# A real TTY and no startup files are needed to trigger zsh's first-user wizard.
python3 - <<'PY'
import os
import subprocess
import tempfile
with tempfile.TemporaryDirectory() as home:
    result = subprocess.run(
        ['script', '--quiet', '--return', '--echo=never', '--command',
         'stty cols 120 rows 40; zsh -i', '/dev/null'],
        input='[[ $ZSH_THEME == ys && -n $PROMPT && $+widgets[fzf-file-widget] == 1 && -z $(compaudit) ]] || exit 1\nprint -r -- tty-shell-$((6 * 7))\nexit\n',
        env={**os.environ, 'HOME': home, 'TERM': 'xterm-256color'},
        text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=15,
    )
    assert result.returncode == 0 and 'tty-shell-42' in result.stdout, result.stdout
    assert 'zsh-newuser-install' not in result.stdout, result.stdout
PY

task_dir=$(mktemp -d)
trap 'rm -rf "$task_dir"' EXIT
cd "$task_dir"
git init -q
printf 'offline fixture\n' > input.txt
git add input.txt
test "$(git diff --cached --name-only)" = input.txt
git lfs env >/dev/null
rg -q fixture input.txt
fd input.txt | rg -q input.txt
7z a -bso0 -bsp0 archive.7z input.txt
mkdir extracted
7z x -bso0 -bsp0 -oextracted archive.7z
cmp input.txt extracted/input.txt
eza --version >/dev/null
zoxide --version >/dev/null
fzf --version
bat --version
printf 'dev-base offline smoke tests passed (%s).\n' "$(uname -m)"
