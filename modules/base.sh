#!/usr/bin/env bash
# Common system, shell and user setup. Called as root by the Dockerfile.
set -euo pipefail

case "${SOURCE_MODE}" in
    connected) ;;
    restricted)
        test -s /run/secrets/repositories.repo || {
            echo 'Restricted builds require the repositories.repo build secret.' >&2; exit 1;
        }
        test -n "${ARTIFACT_MIRROR:-}" || {
            echo 'Restricted builds require ARTIFACT_MIRROR; public fallback is disabled.' >&2; exit 1;
        } ;;
    *) echo "Unknown SOURCE_MODE: ${SOURCE_MODE}" >&2; exit 1 ;;
esac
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

dnf_options=(--setopt=install_weak_deps=false)
if [[ -s /run/secrets/repositories.repo ]]; then
    # Only the supplied .repo file is visible to DNF; image defaults are excluded.
    dnf_options+=(--setopt=reposdir=/run/secrets)
else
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

# The same named artifacts can be supplied by an approved mirror. No retry on a
# different source: a missing or corrupt artifact fails the build.
fetch() {
    local name=$1 url=$2 checksum=$3
    if [[ -n ${ARTIFACT_MIRROR:-} ]]; then
        url="${ARTIFACT_MIRROR%/}/${name}"
    fi
    curl --fail --silent --show-error --location "$url" -o "${task_dir}/${name}"
    printf '%s  %s\n' "$checksum" "${task_dir}/${name}" | sha256sum --check --status
}

omz_revision=8e3f188f0163b652e8c899bc47aae5ba66cfce45
suggestions_revision=85919cd1ffa7d2d5412f6d3fe437ebdbeeec4fc5
highlighting_revision=0c549153c86faeac6078497c9c34a4abb11da001
fetch "oh-my-zsh-${omz_revision}.tar.gz" \
    "https://codeload.github.com/ohmyzsh/ohmyzsh/tar.gz/${omz_revision}" \
    b0c8b5981b27e0295e3018f20a48e545df5ca17d551eb617a66d06daaefd69d9
fetch "zsh-autosuggestions-${suggestions_revision}.tar.gz" \
    "https://codeload.github.com/zsh-users/zsh-autosuggestions/tar.gz/${suggestions_revision}" \
    20665e469e720e674964a66854d5534b9af78cdfd438512746ecd1ade8e819ce
fetch "zsh-syntax-highlighting-${highlighting_revision}.tar.gz" \
    "https://codeload.github.com/zsh-users/zsh-syntax-highlighting/tar.gz/${highlighting_revision}" \
    f33aa1b86af4411e517c2acfff02b56fdf94e873ca5c95687f0f5b65ef7dc871
install -d /opt/oh-my-zsh /opt/zsh-autosuggestions /opt/zsh-syntax-highlighting
tar -xzf "${task_dir}/oh-my-zsh-${omz_revision}.tar.gz" -C /opt/oh-my-zsh --strip-components=1
tar -xzf "${task_dir}/zsh-autosuggestions-${suggestions_revision}.tar.gz" -C /opt/zsh-autosuggestions --strip-components=1
tar -xzf "${task_dir}/zsh-syntax-highlighting-${highlighting_revision}.tar.gz" -C /opt/zsh-syntax-highlighting --strip-components=1
# Upstream archives carry group-writable directories; compaudit correctly rejects
# them when root owns a shared installation. Keep its security check enabled.
chmod -R go-w /opt/oh-my-zsh /opt/zsh-autosuggestions /opt/zsh-syntax-highlighting

case "${TARGETARCH}" in
    amd64)
        rust_arch=x86_64
        eza_sha=35c70c5c43c29108075e58b893234c67ef585f0b53a7eaf8e9e7d4eec9f339b4
        zoxide_sha=566b8401ac2bf1bb8e3c7f823fc7061624b86ad330862ba99bcebd478dce19b0
        tini_sha=c5b0666b4cb676901f90dfcb37106783c5fe2077b04590973b885950611b30ee ;;
    arm64)
        rust_arch=aarch64
        eza_sha=40b87ae8628aa2ff0f0d2dc24ab52f689631366385c3da630bae745671fd71ec
        zoxide_sha=e45793bd38b9ef8aedfda080180a8e34a34ff09a66b0c01f4c610d7ef0ee1bf5
        tini_sha=eae1d3aa50c48fb23b8cbdf4e369d0910dfc538566bfd09df89a774aa84a48b9 ;;
    *) echo "Unsupported target architecture: ${TARGETARCH}" >&2; exit 1 ;;
esac
eza_version=0.23.5
zoxide_version=0.11.0
tini_version=0.19.0
eza_archive="eza-${eza_version}-${rust_arch}-unknown-linux-gnu.tar.gz"
zoxide_archive="zoxide-${zoxide_version}-${rust_arch}-unknown-linux-musl.tar.gz"
tini_binary="tini-${tini_version}-static-${TARGETARCH}"
fetch "$eza_archive" "https://github.com/eza-community/eza/releases/download/v${eza_version}/eza_${rust_arch}-unknown-linux-gnu.tar.gz" "$eza_sha"
fetch "$zoxide_archive" "https://github.com/ajeetdsouza/zoxide/releases/download/v${zoxide_version}/${zoxide_archive}" "$zoxide_sha"
fetch "$tini_binary" "https://github.com/krallin/tini/releases/download/v${tini_version}/tini-static-${TARGETARCH}" "$tini_sha"
tar -xzf "${task_dir}/${eza_archive}" -C "$task_dir"
tar -xzf "${task_dir}/${zoxide_archive}" -C "$task_dir"
install -m 0755 "${task_dir}/eza" "${task_dir}/zoxide" /usr/local/bin/
install -m 0755 "${task_dir}/${tini_binary}" /usr/local/bin/tini
eza --version
zoxide --version
tini --version

install -d /opt/dev-environment /etc/dev-environment
python3 - "$omz_revision" "$suggestions_revision" "$highlighting_revision" \
    "$eza_version" "$zoxide_version" "$tini_version" <<'PY'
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
