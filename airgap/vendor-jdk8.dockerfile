# syntax=docker/dockerfile:1
#
# ONLINE vendoring build for the JDK 8 image. Runs on an internet-connected
# machine to collect every internet-dependent artifact needed to build
# ../jdk8-build.dockerfile OFFLINE in an air-gapped environment. It writes nothing
# into a normal image — the final `export` stage is `FROM scratch`, so
# `docker build -o` dumps the collected files straight to the host. See
# fetch-jdk8.sh.
#
# Unlike the JDK 11 bundle this ships NO thrift compiler, so there is no native
# build stage here (no gcc/bison/flex, no CentOS Stream vault repo) — just the
# RPM/Maven collector. Toolchain: OpenJDK 8 + Maven 3.10.2 + docker CLI.
#
# Output layout (-> airgap/bundle-jdk8/):
#   rpms/*.rpm                         all RPMs + transitive deps (JDK 8, docker CLI, ...)
#   apache-maven-3.10.2-bin.tar.gz      Maven distribution
#
# MUST be built for the target arch:  --platform linux/amd64

ARG UBI_IMAGE=registry.access.redhat.com/ubi8/ubi:8.10

# ---------------------------------------------------------------------------
# Download every RPM (with transitive deps) + the Maven tarball.
# `dnf install --downloadonly` resolves against THIS ubi8 base, which is the same
# base the offline image builds from — so the offline localinstall has exactly the
# deps it needs and no more.
# ---------------------------------------------------------------------------
FROM ${UBI_IMAGE} AS collector
ARG MAVEN_VERSION=3.10.2
ARG MAVEN_SHA512=57d2db6b37e7582119137ade544557bba741b29e62109ef81539a2bdfd6d0e641fdd5d8edb014af1816d0510deac6fac8f347433b3a1aa36316ba85aa77b8119

RUN dnf install -y --setopt=install_weak_deps=false dnf-plugins-core \
    && dnf config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo \
    && mkdir -p /out/rpms \
    && dnf install -y --downloadonly --downloaddir=/out/rpms \
        --setopt=install_weak_deps=false \
        java-1.8.0-openjdk-devel \
        which tar gzip git sudo zsh procps-ng \
        docker-ce-cli \
    && curl -fsSL "https://archive.apache.org/dist/maven/maven-3/${MAVEN_VERSION}/binaries/apache-maven-${MAVEN_VERSION}-bin.tar.gz" \
        -o "/out/apache-maven-${MAVEN_VERSION}-bin.tar.gz" \
    && echo "${MAVEN_SHA512}  /out/apache-maven-${MAVEN_VERSION}-bin.tar.gz" | sha512sum -c -

# ---------------------------------------------------------------------------
# Export the collected bundle to the host via `docker build -o`.
# ---------------------------------------------------------------------------
FROM scratch AS export
COPY --from=collector /out /
