# syntax=docker/dockerfile:1
#
# ONLINE vendoring build. Runs on an internet-connected machine to collect every
# internet-dependent artifact needed to build ../jdk11-build.dockerfile OFFLINE in
# an air-gapped environment. It writes nothing into a normal image — the final
# `export` stage is `FROM scratch`, so `docker build -o` dumps the collected files
# straight to the host. See fetch.sh.
#
# Output layout (-> airgap/bundle/):
#   rpms/*.rpm                         all RPMs + transitive deps (JDK 11, docker CLI, ...)
#   apache-maven-3.10.2-bin.tar.gz      Maven distribution
#   thrift                             Thrift 0.22 compiler, linux/x86_64 binary
#
# MUST be built for the target arch:  --platform linux/amd64

ARG UBI_IMAGE=registry.access.redhat.com/ubi8/ubi:8.10

# ---------------------------------------------------------------------------
# Stage 1: build the Thrift 0.22.0 compiler binary.
# Only the `thrift` generator is needed (--disable-libs), so no language runtimes.
# ---------------------------------------------------------------------------
FROM ${UBI_IMAGE} AS thrift-builder
ARG THRIFT_VERSION=0.22.0
ARG THRIFT_SHA256=794a0e455787960d9f27ab92c38e34da27e8deeda7a5db0e59dc64a00df8a1e5

# bison/flex are not in any UBI 8 repo; pull just those from the CentOS Stream 8
# vault (Stream 8 is EOL so the live mirror 404s — vault is the stable source).
RUN printf '%s\n' \
        '[cs8-appstream-vault]' \
        'name=CentOS Stream 8 AppStream (vault)' \
        'baseurl=https://vault.centos.org/8-stream/AppStream/$basearch/os/' \
        'gpgcheck=0' \
        'enabled=1' \
        > /etc/yum.repos.d/centos-stream8-vault.repo \
    && dnf install -y --setopt=install_weak_deps=false \
        gcc-c++ make automake libtool bison flex pkgconfig tar gzip diffutils \
    && dnf clean all

WORKDIR /tmp/thrift
RUN curl -fsSL "https://archive.apache.org/dist/thrift/${THRIFT_VERSION}/thrift-${THRIFT_VERSION}.tar.gz" \
        -o /tmp/thrift.tar.gz \
    && echo "${THRIFT_SHA256}  /tmp/thrift.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/thrift.tar.gz --strip-components=1 \
    && ./configure --disable-debug --disable-libs --disable-tests --disable-tutorial \
    && make -j"$(nproc)" \
    && make install \
    && thrift --version \
    && test "$(thrift --version)" = "Thrift version ${THRIFT_VERSION}"
# Strip debug symbols (thrift's --disable-debug still compiles with -g): ~149M -> ~5M.
RUN strip /usr/local/bin/thrift && ls -la /usr/local/bin/thrift

# ---------------------------------------------------------------------------
# Stage 2: download every RPM (with transitive deps) + the Maven tarball.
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
        java-11-openjdk-devel \
        which tar gzip git sudo zsh procps-ng \
        docker-ce-cli \
    && curl -fsSL "https://archive.apache.org/dist/maven/maven-3/${MAVEN_VERSION}/binaries/apache-maven-${MAVEN_VERSION}-bin.tar.gz" \
        -o "/out/apache-maven-${MAVEN_VERSION}-bin.tar.gz" \
    && echo "${MAVEN_SHA512}  /out/apache-maven-${MAVEN_VERSION}-bin.tar.gz" | sha512sum -c -

COPY --from=thrift-builder /usr/local/bin/thrift /out/thrift

# ---------------------------------------------------------------------------
# Stage 3: export the collected bundle to the host via `docker build -o`.
# ---------------------------------------------------------------------------
FROM scratch AS export
COPY --from=collector /out /
