# syntax=docker/dockerfile:1

# ======================================================================
# Wafer-Weave base image: free-threaded (no-GIL) CPython 3.14 for dev
# Image tag: ww-python3.14_nogil-dev:0.2
#
# Two-stage build:
#   1) builder  - compiles CPython 3.14 from source with --disable-gil + PGO
#   2) base     - slim runtime; copies the compiled Python, adds dev tooling
#
# Build-time internet IS required (source download, uv, oh-my-zsh). The image
# is meant to be built once online and shipped; runtime needs no network.
#
# Cross-architecture: this builds for whatever `docker buildx --platform`
# selects. On an arm64 Mac, targeting linux/amd64 runs the whole build under
# QEMU emulation (correct, but SLOW — combine with --build-arg ENABLE_PGO=false
# if the emulated PGO build is too slow). Examples:
#   # native (Apple Silicon -> arm64):
#   docker buildx build --platform linux/arm64 -f docker/py314.dockerfile \
#     -t ww-python3.14_nogil-dev:0.2 docker/
#   # cross to x86_64:
#   docker buildx build --platform linux/amd64 -f docker/py314.dockerfile \
#     -t ww-python3.14_nogil-dev:0.2-amd64 docker/
# ======================================================================

# ---- pinned versions (reproducibility) -------------------------------
ARG DEBIAN_BASE=debian:bookworm-slim
ARG PYTHON_VERSION=3.14.6
# SHA256 of Python-${PYTHON_VERSION}.tgz, as published on python.org:
#   https://www.python.org/downloads/release/python-3146/
# Update this hash whenever PYTHON_VERSION changes (they are pinned together).
ARG PYTHON_TARBALL_SHA256=74d0d71d0600e477651a077101d6e62d1e2e69b8e992ba18c993dd643b7ba222
ARG UV_VERSION=0.13.13
ARG ENABLE_PGO=true

# ======================================================================
# Stage 1: builder — compile free-threaded CPython from source
# ======================================================================
FROM ${DEBIAN_BASE} AS builder

# TARGETPLATFORM / TARGETARCH are auto-populated by buildx from --platform.
ARG TARGETPLATFORM
ARG TARGETARCH
ARG PYTHON_VERSION
ARG PYTHON_TARBALL_SHA256
ARG ENABLE_PGO
ENV DEBIAN_FRONTEND=noninteractive

RUN echo "Building CPython for platform=${TARGETPLATFORM} arch=${TARGETARCH}"

# CPython build dependencies. Missing any of these silently drops a stdlib
# module; libssl-dev (ssl/HTTPS) and libffi-dev (ctypes) are non-negotiable.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      build-essential \
      pkg-config \
      ca-certificates \
      wget \
      libssl-dev \
      libffi-dev \
      zlib1g-dev \
      libbz2-dev \
      liblzma-dev \
      libsqlite3-dev \
      libreadline-dev \
      libncursesw5-dev \
      libgdbm-dev \
      libgdbm-compat-dev \
      uuid-dev \
      tk-dev \
      xz-utils \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /usr/src
RUN wget -q "https://www.python.org/ftp/python/${PYTHON_VERSION}/Python-${PYTHON_VERSION}.tgz" \
 && echo "${PYTHON_TARBALL_SHA256}  Python-${PYTHON_VERSION}.tgz" | sha256sum -c - \
 && tar -xf "Python-${PYTHON_VERSION}.tgz"

# --disable-gil       -> free-threaded interpreter (PEP 703), binary python3.14t
# --enable-optimizations + --with-lto -> PGO/LTO, slower build, faster runtime
# Installed into an isolated prefix so it can be COPY'd cleanly into stage 2.
WORKDIR /usr/src/Python-${PYTHON_VERSION}
RUN OPTFLAGS=""; \
    if [ "${ENABLE_PGO}" = "true" ]; then OPTFLAGS="--enable-optimizations --with-lto"; fi; \
    ./configure \
      --prefix=/opt/python \
      --disable-gil \
      ${OPTFLAGS} \
      --with-ensurepip=install \
 && make -j"$(nproc)" \
 && make altinstall \
 && find /opt/python -depth \
      \( -type d -name __pycache__ -o -type d -name test -o -type d -name tests \) \
      -exec rm -rf '{}' +

# ======================================================================
# Stage 2: base — runtime image
# ======================================================================
FROM ${DEBIAN_BASE} AS base

ARG TARGETPLATFORM
ARG TARGETARCH
ARG PYTHON_VERSION
ARG UV_VERSION
ARG INSTALL_OHMYZSH=true

LABEL maintainer="alex-laban" \
      org.opencontainers.image.title="ww-python3.14_nogil-dev" \
      org.opencontainers.image.description="Wafer-Weave free-threaded CPython 3.14 dev base" \
      org.opencontainers.image.architecture="${TARGETARCH}"

# PYTHON_GIL=0 keeps the GIL disabled at runtime; PATH puts our Python first.
ENV TZ=US/Pacific \
    DEBIAN_FRONTEND=noninteractive \
    PYTHON_GIL=0 \
    PATH=/opt/python/bin:/local/.local/bin:$PATH

# Runtime shared libs matching the -dev packages used in the builder, plus the
# dev CLI toolchain. No chromium, no openssh-server, no fonts bundle (moved out
# of the base by design). zsh + pandoc kept intentionally.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      apt-transport-https \
      ca-certificates \
      gnupg \
      lsb-release \
      sudo \
      git \
      curl \
      wget \
      vim \
      nano \
      mc \
      openssh-client \
      zsh \
      pandoc \
      libssl3 \
      libffi8 \
      zlib1g \
      libbz2-1.0 \
      liblzma5 \
      libsqlite3-0 \
      libreadline8 \
      libncursesw6 \
      libgdbm6 \
 && rm -rf /var/lib/apt/lists/*

# Bring in the compiled free-threaded Python from the builder stage.
COPY --from=builder /opt/python /opt/python

# Canonical names -> free-threaded binary; verify the interpreter runs.
RUN ln -sf /opt/python/bin/python3.14t /opt/python/bin/python3 \
 && ln -sf /opt/python/bin/python3.14t /opt/python/bin/python \
 && python3 --version \
 && python3 -c "import ssl, ctypes, sqlite3, lzma, bz2; print('stdlib OK')" \
 && python3 -c "import sys; assert not sys._is_gil_enabled(), 'GIL still enabled'; print('free-threaded OK')" \
 && python3 -c "import platform; print('built for', platform.machine())"

# uv (Astral) - fast, lockfile-based dependency management. Pinned for repro.
RUN python3 -m pip install --no-cache-dir "uv==${UV_VERSION}"

# ---- user: alab, home /local, zsh shell (unchanged from prior base) --
# secure_path MUST include /opt/python/bin, otherwise sudo (used by the
# entrypoint to drop privileges) resets PATH and hides python3/uv. env_keep
# preserves the runtime knobs we set via ENV across the sudo boundary.
RUN adduser --disabled-password --gecos "" --shell /bin/zsh --home /local alab \
 && echo "alab:test" | chpasswd \
 && adduser alab sudo \
 && echo '%sudo ALL=(ALL) NOPASSWD:ALL' >> /etc/sudoers \
 && echo 'Defaults secure_path="/opt/python/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"' >> /etc/sudoers \
 && echo 'Defaults env_keep += "PYTHON_GIL TZ"' >> /etc/sudoers

# ZSH tooling (oh-my-zsh installer is version-pinned -> reproducible).
RUN if [ "${INSTALL_OHMYZSH}" = "true" ]; then \
        sh -c "$(wget -O- https://github.com/deluan/zsh-in-docker/releases/download/v1.2.1/zsh-in-docker.sh)" -- -t robbyrussell || true; \
    fi

# Stage a COMPLETE oh-my-zsh (zsh-in-docker installs the framework into /root)
# plus our ys theme under /opt/ww-skel. Staged here, not /local, because /local
# may be a mounted volume at runtime; the entrypoint / devcontainer hook seeds
# it in. Copying the framework is required — without it .zshrc's
# `source $ZSH/oh-my-zsh.sh` fails and the ys prompt never loads.
RUN mkdir -p /opt/ww-skel \
 && if [ -d /root/.oh-my-zsh ]; then cp -a /root/.oh-my-zsh /opt/ww-skel/.oh-my-zsh; fi \
 && mkdir -p /opt/ww-skel/.oh-my-zsh/custom/themes \
 && tee /opt/ww-skel/.oh-my-zsh/custom/themes/ys.zsh-theme > /dev/null <<'EOF'
# ys theme - minimal prompt
PROMPT='%F{cyan}%n@%m %F{yellow}%~ %F{green}%(!.#.$) %f'
RPROMPT='%F{blue}%*%f'
EOF

RUN tee /opt/ww-skel/.zshrc > /dev/null <<'EOF'
export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="ys"
plugins=(aliases git docker kubectl)
source $ZSH/oh-my-zsh.sh
EOF

RUN chmod -R a+r /opt/ww-skel

# Entrypoint: seed skel into the (possibly mounted) home, then drop to alab.
RUN mkdir -p /usr/local/bin
RUN tee /usr/local/bin/ww-entrypoint.sh > /dev/null <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
# If /local (home) is missing or missing oh-my-zsh, copy defaults from /opt/ww-skel
if [ ! -d /local ]; then
    mkdir -p /local
fi
if [ ! -e /local/.oh-my-zsh ]; then
    cp -a /opt/ww-skel/.oh-my-zsh /local/ || true
fi
if [ ! -e /local/.zshrc ]; then
    cp -a /opt/ww-skel/.zshrc /local/.zshrc || true
fi
# Ensure ownership for alab
chown -R alab:alab /local || true
# Start the requested command as alab. -H sets HOME=/local; PATH comes from
# sudo secure_path (includes /opt/python/bin); PYTHON_GIL/TZ kept via env_keep.
if [ "$#" -gt 0 ]; then
    exec sudo -H -u alab -- "$@"
else
    exec sudo -H -u alab -- zsh
fi
EOF
RUN chmod +x /usr/local/bin/ww-entrypoint.sh

# Workdir (kept empty at build time in case it's an external volume at runtime).
RUN mkdir -p /work && chown alab:alab /work || true
WORKDIR /work

ENTRYPOINT ["/usr/local/bin/ww-entrypoint.sh"]
CMD ["zsh"]
