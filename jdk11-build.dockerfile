# OFFLINE / air-gapped base image for building Spring Boot / Java sources.
#
# This Dockerfile performs ZERO network access. Every internet-dependent artifact
# is pre-fetched by airgap/fetch.sh into airgap/bundle/ on a connected machine and
# consumed here via COPY + offline install. Build it from the REPO ROOT so the
# COPY paths resolve:
#
#   docker build -f jdk11-build.dockerfile \
#       --build-arg UBI_IMAGE=registry.internal.example.com/ubi8/ubi:8.10 \
#       -t alabanou/jdk11-build:latest .
#
# Toolchain (all installed offline):
#   - OpenJDK 11 (java-11-openjdk-devel)
#   - Apache Maven 3.10.2
#   - Apache Thrift compiler 0.22.0
#   - Docker CLI (for Testcontainers, docker-outside-of-docker — see note below)
#
# UBI_IMAGE MUST point at your internal registry's ubi8 image, and its tag should
# match the tag airgap/fetch.sh resolved deps against (default 8.10), so the
# vendored RPMs line up with the base's already-installed packages.
#
# TESTCONTAINERS: this image ships only the docker *client*. At runtime mount the
# host docker socket (docker-outside-of-docker) so Testcontainers launches sibling
# containers on the host daemon:
#   -v /var/run/docker.sock:/var/run/docker.sock
# The socket's GID differs per host, so it is NOT baked in: docker-entrypoint.sh
# reads it at startup and aligns the container's `docker` group to match. Nothing
# to configure — the image works on any host GID. DOCKER_GID below is only the
# placeholder the group is created with at build time.

# The airgap bundle is architecture-specific: every vendored RPM is x86_64/noarch
# and bundle/thrift is an x86-64 ELF binary. So the base is pinned to linux/amd64
# rather than defaulting to the builder's native arch — otherwise building on an
# arm64 workstation (Apple Silicon) silently pulls the aarch64 base and either
# fails the RPM localinstall or ships a thrift that dies with "Exec format error"
# on the target server. Repoint TARGET_PLATFORM only if you re-fetch the bundle
# for another arch (see airgap/fetch.sh).
#
# IMPORTANT when building with buildx: pass the SAME platform on the command line
#   docker buildx build --platform linux/amd64 --provenance=false ...
# This ARG pins only the base layer. Without the matching --platform flag, buildx
# stamps the output index with the *builder's* arch, producing an image whose
# metadata says arm64 while its content is amd64 — docker inspect looks fine, but
# Rancher Desktop / containerd / k8s reject it with manifest errors. And without
# --provenance=false, buildx appends an unknown/unknown attestation manifest that
# older tooling also trips over.
ARG TARGET_PLATFORM=linux/amd64
ARG UBI_IMAGE=registry.internal.example.com/ubi8/ubi:8.10
FROM --platform=${TARGET_PLATFORM} ${UBI_IMAGE}

LABEL maintainer="alabanou"

ARG MAVEN_VERSION=3.10.2
ARG USERNAME=alabanou
ARG USER_UID=1000
ARG USER_GID=1000
ARG DOCKER_GID=999

ENV JAVA_HOME=/usr/lib/jvm/java-11 \
    M2_HOME=/opt/maven \
    MAVEN_HOME=/opt/maven \
    LANG=C.UTF-8
ENV PATH="${M2_HOME}/bin:${JAVA_HOME}/bin:${PATH}"

# --- OS packages: offline localinstall of the vendored RPMs -----------------
# --disablerepo=* guarantees no network repo is consulted; every dep must be
# present in bundle/rpms (fetch.sh vendored them against the same UBI base).
COPY airgap/bundle/rpms/ /tmp/rpms/
RUN dnf -y --disablerepo='*' --nogpgcheck --setopt=install_weak_deps=false \
        localinstall /tmp/rpms/*.rpm \
    && dnf clean all \
    && rm -rf /tmp/rpms /var/cache/dnf

# Point JAVA_HOME at a stable symlink independent of the exact JDK build string.
RUN ln -sfn "$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")" /usr/lib/jvm/java-11

# --- Apache Maven 3.10.2 (vendored tarball) ----------------------------------
COPY airgap/bundle/apache-maven-${MAVEN_VERSION}-bin.tar.gz /tmp/
RUN tar -xzf "/tmp/apache-maven-${MAVEN_VERSION}-bin.tar.gz" -C /opt \
    && ln -sfn "/opt/apache-maven-${MAVEN_VERSION}" /opt/maven \
    && rm -f "/tmp/apache-maven-${MAVEN_VERSION}-bin.tar.gz"

# --- Thrift 0.22.0 compiler (vendored binary) -------------------------------
COPY airgap/bundle/thrift /usr/local/bin/thrift
RUN chmod 0755 /usr/local/bin/thrift \
    && test "$(thrift --version)" = "Thrift version 0.22.0"

# --- Non-root dev user with docker-socket + passwordless sudo ---------------
RUN groupadd --gid "${USER_GID}" "${USERNAME}" \
    && useradd --uid "${USER_UID}" --gid "${USER_GID}" -m -s /bin/zsh "${USERNAME}" \
    && if getent group docker >/dev/null; then groupmod -o --gid "${DOCKER_GID}" docker; \
       else groupadd -o --gid "${DOCKER_GID}" docker; fi \
    && usermod -aG docker "${USERNAME}" \
    && echo "${USERNAME} ALL=(ALL) NOPASSWD:SETENV:ALL" > "/etc/sudoers.d/${USERNAME}" \
    && chmod 0440 "/etc/sudoers.d/${USERNAME}" \
    && mkdir -p /work && chown "${USERNAME}:${USERNAME}" /work

# --- Runtime docker-socket GID alignment ------------------------------------
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod 0755 /usr/local/bin/docker-entrypoint.sh

USER ${USERNAME}
WORKDIR /work
ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]

# Sanity check: `docker run --rm <image>`
CMD ["sh", "-lc", "java -version && mvn -v && thrift --version"]
