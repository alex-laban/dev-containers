#!/bin/sh
# Align the container's `docker` group with the GID of the *mounted* socket.
#
# The host's docker GID varies per machine (999 on some distros, 998, 130, 20 on
# Docker Desktop / macOS...), so baking it at build time makes the image work on
# exactly one host. Instead we look at the socket at startup and fix the group
# then, using the passwordless sudo the dev user already has.
#
# Changing /etc/group is not enough: a process's supplementary groups are set at
# exec time and never re-read. So after fixing the group we re-exec ourselves via
# `sudo -u`, which runs initgroups() and picks up the new membership.
set -eu

SOCK=${DOCKER_SOCKET:-/var/run/docker.sock}
ME=$(id -un)

fix_docker_gid() {
    [ -S "$SOCK" ] || return 0                       # no socket mounted, nothing to do
    [ "${_DOCKER_GID_FIXED:-}" != "1" ] || return 0  # already re-exec'd once

    sock_gid=$(stat -c %g "$SOCK")

    # Already a member (e.g. rootless docker, socket owned by our own group)?
    for g in $(id -G); do
        [ "$g" = "$sock_gid" ] && return 0
    done

    # Reuse whatever group already owns that GID, else retarget `docker` to it.
    grp=$(getent group "$sock_gid" | cut -d: -f1)
    if [ -z "$grp" ]; then
        grp=docker
        sudo groupmod -o -g "$sock_gid" docker
    fi
    sudo usermod -aG "$grp" "$ME"

    # Re-exec as the same user so initgroups() applies the new membership.
    # -E keeps the image's ENV (JAVA_HOME, ...). PATH needs its OWN flag: sudo's
    # secure_path (/sbin:/bin:/usr/sbin:/usr/bin) overrides even -E, silently
    # dropping /usr/local/bin and every toolchain dir the image put on PATH —
    # --preserve-env=PATH wins over secure_path. The sudoers SETENV tag allows it.
    export _DOCKER_GID_FIXED=1
    exec sudo -E --preserve-env=PATH -u "$ME" -- "$0" "$@"
}

fix_docker_gid "$@"
exec "$@"
