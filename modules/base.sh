#!/usr/bin/env bash
# Common system, shell and user setup. Called as root by the Dockerfile.
set -euo pipefail

source /tmp/modules/sources.sh
source /tmp/modules/versions/base.env
[[ ${USER_UID} =~ ^[0-9]+$ && ${USER_UID} -gt 0 ]]
[[ ${USER_GID} =~ ^[0-9]+$ && ${USER_GID} -gt 0 ]]
if getent passwd "${USERNAME}" || getent passwd "${USER_UID}"; then
    echo "Username or UID is already in use: ${USERNAME}/${USER_UID}" >&2
    exit 1
fi

if [[ -s /run/secrets/corporate-ca ]]; then
    install -m 0644 /run/secrets/corporate-ca /etc/pki/ca-trust/source/anchors/corporate-ca.crt
    update-ca-trust
fi

if [[ ! -s /run/secrets/repositories.repo ]]; then
    dnf -y install --setopt=install_weak_deps=false dnf-plugins-core epel-release
    dnf config-manager --set-enabled crb
fi
# The official image uses coreutils-single; explicitly replace that package
# instead of allowing DNF to erase arbitrary conflicting dependencies.
if rpm -q coreutils-single >/dev/null; then
    dnf "${dnf_options[@]}" -y swap coreutils-single coreutils
fi
dnf "${dnf_options[@]}" -y install \
    zsh bash bash-completion tmux fzf bat ripgrep fd-find \
    coreutils findutils grep sed gawk diffutils patch dos2unix glibc-langpack-en \
    file which tree less man-db vim-enhanced nano rsync procps-ng psmisc lsof \
    ncdu inotify-tools xxd util-linux hostname \
    tar gzip bzip2 xz zstd zip unzip 7zip \
    git git-lfs openssh-clients curl-minimal wget openssl ca-certificates \
    iproute iputils bind-utils nmap-ncat python3

# Global shell setup also covers a new, empty mounted home.
echo 'zsh-newuser-install() { :; }' >> /etc/zshenv

task_dir=$(mktemp -d)
trap 'rm -rf "$task_dir"' EXIT

fetch "oh-my-zsh-${OMZ_REVISION}.tar.gz" \
    "https://codeload.github.com/ohmyzsh/ohmyzsh/tar.gz/${OMZ_REVISION}" \
    "$OMZ_SHA256"
fetch "zsh-autosuggestions-${SUGGESTIONS_REVISION}.tar.gz" \
    "https://codeload.github.com/zsh-users/zsh-autosuggestions/tar.gz/${SUGGESTIONS_REVISION}" \
    "$SUGGESTIONS_SHA256"
fetch "zsh-syntax-highlighting-${HIGHLIGHTING_REVISION}.tar.gz" \
    "https://codeload.github.com/zsh-users/zsh-syntax-highlighting/tar.gz/${HIGHLIGHTING_REVISION}" \
    "$HIGHLIGHTING_SHA256"
install -d /opt/oh-my-zsh /opt/zsh-autosuggestions /opt/zsh-syntax-highlighting
tar -xzf "${task_dir}/oh-my-zsh-${OMZ_REVISION}.tar.gz" -C /opt/oh-my-zsh --strip-components=1
tar -xzf "${task_dir}/zsh-autosuggestions-${SUGGESTIONS_REVISION}.tar.gz" -C /opt/zsh-autosuggestions --strip-components=1
tar -xzf "${task_dir}/zsh-syntax-highlighting-${HIGHLIGHTING_REVISION}.tar.gz" -C /opt/zsh-syntax-highlighting --strip-components=1
# Upstream archives carry group-writable directories; compaudit correctly rejects
# them when root owns a shared installation. Keep its security check enabled.
chmod -R go-w /opt/oh-my-zsh /opt/zsh-autosuggestions /opt/zsh-syntax-highlighting

case "${TARGETARCH}" in
    amd64)
        rust_arch=x86_64
        eza_sha=$EZA_AMD64_SHA256
        zoxide_sha=$ZOXIDE_AMD64_SHA256
        tini_sha=$TINI_AMD64_SHA256 ;;
    arm64)
        rust_arch=aarch64
        eza_sha=$EZA_ARM64_SHA256
        zoxide_sha=$ZOXIDE_ARM64_SHA256
        tini_sha=$TINI_ARM64_SHA256 ;;
    *) echo "Unsupported target architecture: ${TARGETARCH}" >&2; exit 1 ;;
esac
eza_archive="eza-${EZA_VERSION}-${rust_arch}-unknown-linux-gnu.tar.gz"
zoxide_archive="zoxide-${ZOXIDE_VERSION}-${rust_arch}-unknown-linux-musl.tar.gz"
tini_binary="tini-${TINI_VERSION}-static-${TARGETARCH}"
fetch "$eza_archive" "https://github.com/eza-community/eza/releases/download/v${EZA_VERSION}/eza_${rust_arch}-unknown-linux-gnu.tar.gz" "$eza_sha"
fetch "$zoxide_archive" "https://github.com/ajeetdsouza/zoxide/releases/download/v${ZOXIDE_VERSION}/${zoxide_archive}" "$zoxide_sha"
fetch "$tini_binary" "https://github.com/krallin/tini/releases/download/v${TINI_VERSION}/tini-static-${TARGETARCH}" "$tini_sha"
tar -xzf "${task_dir}/${eza_archive}" -C "$task_dir"
tar -xzf "${task_dir}/${zoxide_archive}" -C "$task_dir"
install -m 0755 "${task_dir}/eza" "${task_dir}/zoxide" /usr/local/bin/
install -m 0755 "${task_dir}/${tini_binary}" /usr/local/bin/tini
eza --version
zoxide --version
tini --version

install -d /opt/dev-environment /etc/dev-environment
python3 - "$OMZ_REVISION" "$SUGGESTIONS_REVISION" "$HIGHLIGHTING_REVISION" \
    "$EZA_VERSION" "$ZOXIDE_VERSION" "$TINI_VERSION" <<'PY'
import json
from pathlib import Path
import sys
revisions = dict(zip(("oh-my-zsh", "zsh-autosuggestions", "zsh-syntax-highlighting"), sys.argv[1:4], strict=True))
external = dict(zip(("eza", "zoxide", "tini"), sys.argv[4:], strict=True))
Path('/etc/dev-environment/versions.json').write_text(json.dumps({'shell_revisions': revisions, 'external_tools': external}) + '\n')
PY

# Reuse an existing group with the requested GID; never change a base system user.
if ! getent group "${USER_GID}" >/dev/null; then
    groupadd --gid "${USER_GID}" "${USERNAME}"
fi
useradd --uid "${USER_UID}" --gid "${USER_GID}" --home-dir /local --create-home --shell /bin/zsh "${USERNAME}"
install -d -o "${USER_UID}" -g "${USER_GID}" /work /local/.local/bin /local/.cache
chown -R "${USER_UID}:${USER_GID}" /local

dnf "${dnf_options[@]}" clean all
rm -rf /var/cache/dnf
