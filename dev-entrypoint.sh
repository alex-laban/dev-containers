#!/bin/sh
# Base-image entrypoint: prepare a bind-mounted $HOME, then chain to the
# docker-socket GID fixer.
#
# /local is designed to be a HOST BIND MOUNT (vscode-server lives there). A mount
# shadows whatever the image put in /local, so the dotfiles seeded at build time
# by useradd vanish behind an (initially empty) host dir. Two runtime repairs:
#
#  1. ownership: on a Linux host the mounted dir keeps the host owner's UID. If
#     that isn't us, nothing (vscode-server included) can write. Fix the top-level
#     dir only — never recurse into host files.
#  2. seeding: copy any dotfile from /etc/skel that is missing in $HOME (cp -n
#     semantics: existing files are never clobbered, so user customizations and
#     later re-runs are safe).
set -eu

if [ -d "$HOME" ]; then
    [ -w "$HOME" ] || sudo chown "$(id -u):$(id -g)" "$HOME"
    for f in /etc/skel/.[!.]* /etc/skel/..?* /etc/skel/*; do
        [ -e "$f" ] || continue                      # unmatched glob literal
        base=$(basename "$f")
        [ -e "$HOME/$base" ] || cp -a "$f" "$HOME/$base"
    done
fi

exec /usr/local/bin/docker-entrypoint.sh "$@"
