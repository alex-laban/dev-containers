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
import shutil
root = Path('/etc/dev-environment')
for tool in json.loads((root / 'tools.json').read_text()):
    assert shutil.which(tool['command']) == tool['path'], tool
versions = json.loads((root / 'versions.json').read_text())
assert versions['rpm_packages']
assert len(versions['shell_revisions']) == 3
assert (root / 'capabilities.md').stat().st_size > 0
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
