#!/usr/bin/env bash
# Shared Docker client installation for every final development image.
set -euo pipefail
export HOME=/root
source /tmp/modules/sources.sh
source /tmp/modules/versions/docker.env

case "$TARGETARCH" in
    amd64)
        rpm_arch=x86_64
        cli_sha=$DOCKER_CLI_AMD64_SHA256
        compose_sha=$DOCKER_COMPOSE_AMD64_SHA256
        buildx_sha=$DOCKER_BUILDX_AMD64_SHA256 ;;
    arm64)
        rpm_arch=aarch64
        cli_sha=$DOCKER_CLI_ARM64_SHA256
        compose_sha=$DOCKER_COMPOSE_ARM64_SHA256
        buildx_sha=$DOCKER_BUILDX_ARM64_SHA256 ;;
    *) echo "Unsupported Docker client architecture: $TARGETARCH" >&2; exit 1 ;;
esac

task_dir=$(mktemp -d)
trap 'rm -rf "$task_dir"' EXIT
# Docker's published RPM key fingerprint:
# 060A 61C5 1B55 8A7F 742B 77AA C52F EB6B 621E 9F35
fetch docker-rpm-key.asc https://download.docker.com/linux/alma/gpg "$DOCKER_KEY_SHA256"
rpm --import "$task_dir/docker-rpm-key.asc"
fetch_rpm() {
    local filename="$1-$2-${DOCKER_RPM_RELEASE}.${rpm_arch}.rpm"
    fetch "$filename" "https://download.docker.com/linux/alma/10/${rpm_arch}/stable/Packages/${filename}" "$3"
    rpmkeys --checksig "$task_dir/$filename"
}
fetch_rpm docker-ce-cli "$DOCKER_CLI_VERSION" "$cli_sha"
fetch_rpm docker-compose-plugin "$DOCKER_COMPOSE_VERSION" "$compose_sha"
fetch_rpm docker-buildx-plugin "$DOCKER_BUILDX_VERSION" "$buildx_sha"
dnf "${dnf_options[@]}" -y --setopt=localpkg_gpgcheck=true install "$task_dir"/*.rpm
dnf "${dnf_options[@]}" clean all
rm -rf /var/cache/dnf

python3 - "$DOCKER_CLI_VERSION" "$DOCKER_COMPOSE_VERSION" "$DOCKER_BUILDX_VERSION" <<'PY'
import json, sys
from pathlib import Path
p = Path('/etc/dev-environment/versions.json')
v = json.loads(p.read_text())
v['docker'] = dict(zip(('client', 'compose', 'buildx'), sys.argv[1:], strict=True))
p.write_text(json.dumps(v) + '\n')
PY
