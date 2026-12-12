#!/bin/sh
# Official stable 1.100.1 components, pinned by the upstream release manifest.
set -eu
task_dir="$(mktemp -d)"
trap 'rm -rf "$task_dir"' EXIT
cd "$task_dir"
while read -r checksum archive; do
    curl -fsSL "https://static.rust-lang.org/dist/2026-11-27/$archive" -o "$archive"
    echo "$checksum  $archive" | sha256sum -c -
    tar -xJf "$archive"
    sh "${archive%.tar.xz}/install.sh" --prefix=/opt/rust --disable-ldconfig
    rm -rf "$archive" "${archive%.tar.xz}"
done < /opt/dev-tools/rust-toolchain.sha256
