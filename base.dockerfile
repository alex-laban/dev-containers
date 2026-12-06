# syntax=docker/dockerfile:1
#
# COMMON dev-container base image. Every environment-specific image (jdk8, jdk11,
# jdk25, python 3.7.9 / 3.14 / 3.14-nogil, c++) is built `FROM` this one and adds
# only its own runtime on top. Everything a dev container shares lives here:
#
#   - non-root user (USERNAME build arg) with passwordless sudo
#   - HOME pinned to /local (a common, mountable home across all derived images)
#   - zsh + oh-my-zsh, theme `ys`, plugins: git docker docker-compose kubectl
#   - docker CLI + compose plugin, with runtime docker-socket GID alignment so
#     `docker info` / `docker ps` work against the mounted host socket (see the
#     docker-outside-of-docker note below) on ANY host GID, no build arg needed
#   - tini as PID 1 (proper signal forwarding + zombie reaping for docker/testcontainers)
#   - en_US.UTF-8 locale
#   - a batteries-included dev toolset (see the dnf list)
#
# Built on an internet-CONNECTED machine (installs straight from repos + pulls tini
# and yq from GitHub). Push the result to your internal registry; the air-gapped
# derived images then do `FROM <registry>/dev-base` and localinstall their runtime.
#
# Build (from the repo root, so `COPY docker-entrypoint.sh` resolves):
#   docker buildx build --load --platform linux/amd64 --provenance=false --sbom=false \
#       -f base.dockerfile --build-arg USERNAME=alabanou \
#       -t alexlaban/dev-base:0.1 .
#
# The architecture is set by --platform alone: it selects the base layers and
# stamps the output index. The deployment target is linux/amd64, so ALWAYS pass
# it — without the flag buildx builds for the builder's native arch (arm64 on an
# Apple Silicon Mac). --provenance=false drops the unknown/unknown attestation
# manifest older tooling trips over.
#
# Native arm64 variant, for running on an Apple Silicon Mac without emulation
# (use a separate tag so it does not replace the amd64 image):
#   docker buildx build --load --platform linux/arm64 --provenance=false --sbom=false \
#       -f base.dockerfile -t base-dev:1.0-arm64 .
ARG UBI_IMAGE=registry.access.redhat.com/ubi8/ubi:8.10
FROM ${UBI_IMAGE}

LABEL maintainer="alabanou"

ARG USERNAME=alabanou
ARG USER_UID=1000
ARG USER_GID=1000
ARG DOCKER_GID=999
# tini is stable at 0.19.0; bump YQ_VERSION per https://github.com/mikefarah/yq/releases
ARG TINI_VERSION=v0.19.0
ARG YQ_VERSION=v4.44.6

ENV ZSH=/opt/oh-my-zsh \
    EDITOR=vim

# --- OS packages ------------------------------------------------------------
# docker-ce.repo is added for the docker CLI + compose plugin (targets el8, installs
# cleanly on UBI 8, same as the vendoring build). glibc-langpack-en provides the
# en_US.UTF-8 locale (UBI ships only C.UTF-8 by default).
# `tree` is the one tool absent from all UBI 8 repos, so its RPM comes from the
# CentOS Stream 8 vault (binary-compatible, same trick as bison/flex in
# airgap/vendor.dockerfile) — dnf accepts the URL in the same transaction.
RUN dnf install -y --setopt=install_weak_deps=false dnf-plugins-core \
    && dnf config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo \
    && dnf install -y --setopt=install_weak_deps=false \
        sudo zsh git curl wget \
        ca-certificates glibc-langpack-en \
        which tar gzip unzip zip \
        vim-enhanced nano less file \
        procps-ng iproute net-tools lsof strace \
        jq \
        docker-ce-cli docker-compose-plugin \
        "https://vault.centos.org/8-stream/BaseOS/$(uname -m)/os/Packages/tree-1.7.0-15.el8.$(uname -m).rpm" \
    && dnf clean all \
    && rm -rf /var/cache/dnf

# Locale env is set only AFTER glibc-langpack-en exists — declaring it earlier
# makes every preceding RUN spew "setlocale: cannot change locale" warnings.
ENV LANG=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8

# --- tini (PID 1) + yq (not packaged for UBI) -------------------------------
# tini is verified against its published sha256; yq is fetched directly.
# The release assets are named amd64/arm64, picked to match the image's arch.
RUN set -eux; \
    case "$(uname -m)" in x86_64) arch=amd64 ;; aarch64) arch=arm64 ;; \
        *) echo "unsupported arch: $(uname -m)" >&2; exit 1 ;; esac; \
    curl -fsSL "https://github.com/krallin/tini/releases/download/${TINI_VERSION}/tini-static-${arch}" \
        -o /usr/local/bin/tini; \
    curl -fsSL "https://github.com/krallin/tini/releases/download/${TINI_VERSION}/tini-static-${arch}.sha256sum" \
        -o /tmp/tini.sha256; \
    echo "$(cut -d' ' -f1 /tmp/tini.sha256)  /usr/local/bin/tini" | sha256sum -c -; \
    chmod 0755 /usr/local/bin/tini; \
    curl -fsSL "https://github.com/mikefarah/yq/releases/download/${YQ_VERSION}/yq_linux_${arch}" \
        -o /usr/local/bin/yq; \
    chmod 0755 /usr/local/bin/yq; \
    rm -f /tmp/tini.sha256; \
    tini --version && yq --version

# --- oh-my-zsh (shared, outside HOME so a mounted /local volume can't shadow it) ---
# The framework lives in /opt; the theme `ys` and all four plugins are built in, so
# nothing else is cloned. The .zshrc goes into /etc/skel so `useradd -m` seeds it
# into /local, and derived images / fresh homes inherit it too.
RUN git clone --depth=1 https://github.com/ohmyzsh/ohmyzsh.git "${ZSH}"
RUN cat > /etc/skel/.zshrc <<'EOF'
export ZSH="/opt/oh-my-zsh"
ZSH_THEME="ys"

# This image bakes a fixed oh-my-zsh; disable self-update (it can't write to /opt
# as non-root anyway).
DISABLE_AUTO_UPDATE="true"
zstyle ':omz:update' mode disabled

plugins=(git docker docker-compose kubectl)
source "$ZSH/oh-my-zsh.sh"

# keep completion cache in HOME (/local), not the read-only framework dir
export ZSH_COMPDUMP="$HOME/.zcompdump"
export PATH="$HOME/.local/bin:$PATH"
EOF

# --- Runtime entrypoints ----------------------------------------------------
# dev-entrypoint.sh runs first: /local is expected to be a HOST BIND MOUNT
# (vscode-server lives there), which shadows the image's /local — so it re-seeds
# missing dotfiles from /etc/skel and fixes the mount's top-level ownership.
# It then chains to docker-entrypoint.sh, which aligns the container's `docker`
# group with the GID of the mounted /var/run/docker.sock so `docker info` /
# `docker ps` work on any host, no build arg needed.
COPY --chmod=0755 docker-entrypoint.sh dev-entrypoint.sh /usr/local/bin/

# --- Non-root dev user: HOME=/local, docker group, passwordless sudo --------
# useradd --create-home seeds /local from /etc/skel (so .zshrc lands there). The
# docker group + sudoers line mirror the jdk images so docker-entrypoint.sh can
# realign the socket GID at runtime.
#
# This MUST stay the LAST RUN executed as root, with the chown last in it: when
# building amd64 on Apple Silicon, Rosetta drops a cache dir into $HOME of any
# later emulated root step, leaving a root-owned /local/.cache that breaks the
# user's shell (oh-my-zsh cannot write its cache). The rm guards against any
# earlier root droppings the same way.
RUN groupadd --gid "${USER_GID}" "${USERNAME}" \
    && useradd --uid "${USER_UID}" --gid "${USER_GID}" \
        --home-dir /local --create-home --shell /bin/zsh "${USERNAME}" \
    && if getent group docker >/dev/null; then groupmod -o --gid "${DOCKER_GID}" docker; \
       else groupadd -o --gid "${DOCKER_GID}" docker; fi \
    && usermod -aG docker "${USERNAME}" \
    && echo "${USERNAME} ALL=(ALL) NOPASSWD:SETENV:ALL" > "/etc/sudoers.d/${USERNAME}" \
    && chmod 0440 "/etc/sudoers.d/${USERNAME}" \
    && rm -rf /local/.cache \
    && chown -R "${USER_UID}:${USER_GID}" /local

# HOME is set after user creation so no earlier root layer writes into /local.
# Everything below is image metadata only — no process runs, so Rosetta cannot
# re-create a root-owned /local/.cache past this point.
ENV HOME=/local

USER ${USERNAME}
WORKDIR /local

# tini is PID 1; it execs the home-seeding entrypoint, which chains to the
# socket-fix entrypoint, which finally execs the CMD.
# Dev-container tooling (VS Code) typically overrides CMD with `sleep infinity`.
ENTRYPOINT ["/usr/local/bin/tini", "--", "/usr/local/bin/dev-entrypoint.sh"]
CMD ["zsh"]
