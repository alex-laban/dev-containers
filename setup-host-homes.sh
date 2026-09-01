#!/usr/bin/env bash
#
# Optional, run once per machine.
#
# The dev containers keep each toolchain's home (/local) in a named Docker
# volume. By default Docker manages that storage internally. This script instead
# backs each volume with a directory on YOUR host, so you can browse, back up or
# pre-seed it — without putting any host path into devcontainer.json.
#
# Usage:
#   .devcontainer/setup-host-homes.sh [BASE_DIR]
#
# BASE_DIR defaults to ~/work/development/local. Each toolchain gets a
# subdirectory under it. Pick whatever layout you like — it is local to you.
#
# To go back to Docker-managed storage, just remove the volumes:
#   docker volume rm ww-py-home ww-java-home

set -euo pipefail

BASE_DIR="${1:-$HOME/work/development/local}"

# volume name -> subdirectory
VOLUMES=(
  "ww-py-home:py-dev"
  "ww-java-home:java-dev"
)

echo "Backing dev container homes with host directories under: $BASE_DIR"
echo

for entry in "${VOLUMES[@]}"; do
    volume="${entry%%:*}"
    subdir="${entry##*:}"
    path="$BASE_DIR/$subdir"

    mkdir -p "$path"

    if docker volume inspect "$volume" >/dev/null 2>&1; then
        current="$(docker volume inspect "$volume" --format '{{index .Options "device"}}' 2>/dev/null || true)"
        if [ "$current" = "$path" ]; then
            echo "  $volume -> $path (already bound, skipping)"
            continue
        fi
        echo "  $volume exists and is NOT bound to $path."
        echo "     Existing binding: ${current:-<Docker-managed storage>}"
        echo "     Remove it first if you want to rebind:  docker volume rm $volume"
        echo "     (this deletes that container's home: extensions, shell history, ~/.m2)"
        continue
    fi

    docker volume create --driver local \
        --opt type=none \
        --opt device="$path" \
        --opt o=bind \
        "$volume" >/dev/null
    echo "  $volume -> $path (created)"
done

echo
echo "Done. Open a dev container as usual; its home now lives on the host."
echo "Note: on Docker Desktop the path must be inside a shared location"
echo "(/Users, /Volumes, /private, /tmp by default) or the mount will fail."
