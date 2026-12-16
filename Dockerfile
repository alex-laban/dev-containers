# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

# BuildKit follows stage dependencies; dev-base does not need a separate build.
ARG BASE_IMAGE=docker.io/library/almalinux:10@sha256:ccf217024b3d5e268cc208d1edb384a1edee6359370cf6ea1ecbc42254e57375
FROM ${BASE_IMAGE} AS base-runtime

ARG TARGETARCH
ARG USERNAME=dev
ARG USER_UID=1000
ARG USER_GID=1000
ARG SOURCE_MODE=connected
ARG ARTIFACT_MIRROR

RUN --mount=type=bind,source=modules/base.sh,target=/tmp/modules/base.sh,ro \
    --mount=type=bind,source=modules/sources.sh,target=/tmp/modules/sources.sh,ro \
    --mount=type=bind,source=modules/versions/base.env,target=/tmp/modules/versions/base.env,ro \
    --mount=type=secret,id=repositories.repo \
    --mount=type=secret,id=corporate-ca \
    bash /tmp/modules/base.sh

# Shell edits reuse the expensive package installation layer.
COPY modules/shell.zsh /opt/dev-environment/shell.zsh
RUN printf '\nsource /opt/dev-environment/shell.zsh\n' >> /etc/zshrc

ENV HOME=/local \
    LANG=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8 \
    ZSH=/opt/oh-my-zsh \
    EDITOR=vim \
    UV_SYSTEM_CERTS=1 \
    REQUESTS_CA_BUNDLE=/etc/pki/tls/certs/ca-bundle.crt
ENV PATH="/local/.local/bin:${PATH}"

USER ${USERNAME}
WORKDIR /work
ENTRYPOINT ["/usr/local/bin/tini", "--"]
CMD ["zsh"]

# Only final stages receive metadata; derived installation stages never inherit it.
FROM base-runtime AS dev-base
USER root
# Common client updates reuse the expensive language installation layers.
RUN --mount=type=bind,source=modules/docker.sh,target=/tmp/modules/docker.sh,ro \
    --mount=type=bind,source=modules/sources.sh,target=/tmp/modules/sources.sh,ro \
    --mount=type=bind,source=modules/versions/docker.env,target=/tmp/modules/versions/docker.env,ro \
    --mount=type=secret,id=repositories.repo \
    bash /tmp/modules/docker.sh
RUN --mount=type=bind,source=modules/inventory.py,target=/tmp/inventory.py,ro \
    HOME=/root /usr/bin/python3 /tmp/inventory.py
USER ${USERNAME}
ARG IMAGE_VERSION=0.2.0
ARG SOURCE_REVISION=uncommitted
LABEL org.opencontainers.image.title="dev-base" \
      org.opencontainers.image.description="Non-root AlmaLinux development environment" \
      org.opencontainers.image.version="${IMAGE_VERSION}" \
      org.opencontainers.image.revision="${SOURCE_REVISION}"

FROM base-runtime AS python-native
USER root
ARG BUILD_JOBS=4
ARG BOOST_VERSION
RUN --mount=type=bind,source=modules/cpp.sh,target=/tmp/modules/cpp.sh,ro \
    --mount=type=bind,source=modules/sources.sh,target=/tmp/modules/sources.sh,ro \
    --mount=type=bind,source=modules/versions/cpp.env,target=/tmp/modules/versions/cpp.env,ro \
    --mount=type=secret,id=repositories.repo \
    bash /tmp/modules/cpp.sh
ENV CMAKE_PREFIX_PATH=/opt/boost \
    BOOST_ROOT=/opt/boost \
    PKG_CONFIG_PATH=/usr/local/lib/pkgconfig:/usr/local/lib64/pkgconfig \
    CPATH=/opt/boost/include \
    LIBRARY_PATH=/opt/boost/lib

FROM python-native AS python-runtime
ARG PYTHON_VERSION=3.14
ARG PYTHON_VARIANT=gil
RUN --mount=type=bind,source=modules/python.sh,target=/tmp/modules/python.sh,ro \
    --mount=type=bind,source=modules/sources.sh,target=/tmp/modules/sources.sh,ro \
    --mount=type=bind,source=modules/versions/python.env,target=/tmp/modules/versions/python.env,ro \
    --mount=type=secret,id=repositories.repo \
    bash /tmp/modules/python.sh
ENV PATH="/opt/python/bin:${PATH}"

# Tool dependency changes do not rebuild CPython or Boost.Python.
RUN --mount=type=bind,source=modules/python-tools.sh,target=/tmp/modules/python-tools.sh,ro \
    --mount=type=bind,source=modules/sources.sh,target=/tmp/modules/sources.sh,ro \
    --mount=type=bind,source=modules/versions/python-tools.env,target=/tmp/modules/versions/python-tools.env,ro \
    --mount=type=bind,source=modules/python-tools.lock,target=/tmp/modules/python-tools.lock,ro \
    --mount=type=secret,id=repositories.repo \
    --mount=type=secret,id=python-index \
    bash /tmp/modules/python-tools.sh
RUN --mount=type=bind,source=modules/docker.sh,target=/tmp/modules/docker.sh,ro \
    --mount=type=bind,source=modules/sources.sh,target=/tmp/modules/sources.sh,ro \
    --mount=type=bind,source=modules/versions/docker.env,target=/tmp/modules/versions/docker.env,ro \
    --mount=type=secret,id=repositories.repo \
    bash /tmp/modules/docker.sh
RUN --mount=type=bind,source=modules/inventory.py,target=/tmp/inventory.py,ro \
    HOME=/root /usr/bin/python3 /tmp/inventory.py
USER ${USERNAME}

FROM python-runtime AS dev-python
ARG IMAGE_VERSION=0.2.0
ARG SOURCE_REVISION=uncommitted
LABEL org.opencontainers.image.title="dev-python" \
      org.opencontainers.image.description="Python and native wheel development environment" \
      org.opencontainers.image.version="${IMAGE_VERSION}" \
      org.opencontainers.image.revision="${SOURCE_REVISION}"
