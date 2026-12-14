# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

# BuildKit follows stage dependencies; dev-base does not need a separate build.
ARG BASE_IMAGE=docker.io/library/almalinux:10@sha256:ccf217024b3d5e268cc208d1edb384a1edee6359370cf6ea1ecbc42254e57375
FROM ${BASE_IMAGE} AS dev-base

ARG TARGETARCH
ARG USERNAME=dev
ARG USER_UID=1000
ARG USER_GID=1000
ARG SOURCE_MODE=connected
ARG ARTIFACT_MIRROR

RUN --mount=type=bind,source=modules/base.sh,target=/tmp/base.sh,ro \
    --mount=type=secret,id=repositories.repo \
    --mount=type=secret,id=corporate-ca \
    bash /tmp/base.sh

# Shell/inventory edits reuse the expensive package installation layer.
COPY modules/shell.zsh /opt/dev-environment/shell.zsh
RUN --mount=type=bind,source=modules/inventory.py,target=/tmp/inventory.py,ro \
    python3 /tmp/inventory.py \
    && printf '\nsource /opt/dev-environment/shell.zsh\n' >> /etc/zshrc

ENV HOME=/local \
    LANG=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8 \
    ZSH=/opt/oh-my-zsh \
    EDITOR=vim
ENV PATH="/local/.local/bin:${PATH}"

# Release metadata must not invalidate installation layers.
ARG IMAGE_VERSION=0.1.0-dev
ARG SOURCE_REVISION=uncommitted
LABEL org.opencontainers.image.title="dev-base" \
      org.opencontainers.image.description="Non-root AlmaLinux development environment" \
      org.opencontainers.image.version="${IMAGE_VERSION}" \
      org.opencontainers.image.revision="${SOURCE_REVISION}"

USER ${USERNAME}
WORKDIR /work
ENTRYPOINT ["/usr/local/bin/tini", "--"]
CMD ["zsh"]
