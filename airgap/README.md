# Air-gapped build of the JDK 11 Spring Boot build image

Two machines are involved: a connected machine that collects everything needing the internet, and the air-gapped work environment that does the actual image build with zero network access.

## 1. On a connected machine (has Docker + internet)

```bash
cd airgap
./fetch.sh
```

This produces `airgap/bundle/` containing:

- `rpms/*.rpm` — every RPM plus transitive deps (OpenJDK 11, docker CLI, git/sudo/zsh/procps-ng, ...), resolved against UBI 8.10.
- `apache-maven-3.10.2-bin.tar.gz` — the Maven distribution.
- `thrift` — the Thrift 0.22 compiler, prebuilt as a stripped linux/x86_64 binary.
- `SHA256SUMS` — checksums for transfer verification.

Everything is built for `linux/amd64` regardless of host arch (works from Apple Silicon). Override the base tag if your registry serves a different one: `UBI_IMAGE=registry.access.redhat.com/ubi8/ubi:8.10 ./fetch.sh` — keep it identical to the ubi8 tag in step 2 so the offline RPM install matches the base's already-installed packages.

## 2. Transfer

Copy the repo (or at least `jdk11-build.dockerfile` + `airgap/bundle/`) into the air-gapped environment. Optionally verify with `cd airgap/bundle && shasum -c SHA256SUMS`.

## 3. In the air-gapped work environment (no internet)

Build from the repo root, pointing `UBI_IMAGE` at your internal registry's ubi8 (same 8.10 tag):

```bash
docker build -f jdk11-build.dockerfile \
    --build-arg UBI_IMAGE=registry.internal.example.com/ubi8/ubi:8.10 \
    -t alabanou/jdk11-build:latest .
```

The build makes no network calls: RPMs install via `dnf --disablerepo='*' localinstall`, Maven and Thrift are `COPY`ed from the bundle.

## Testcontainers at runtime

The image ships the docker *client* only. Run the dev container with the host docker socket mounted (docker-outside-of-docker) so Testcontainers launches sibling containers on the WSL daemon:

```bash
docker run -v /var/run/docker.sock:/var/run/docker.sock ...
```

No GID configuration is needed. The socket's group differs per host (999, 998, 130, 0 on Docker Desktop...), so `docker-entrypoint.sh` reads it at container startup and aligns the container's `docker` group to match, then re-execs as the non-root user so the new membership takes effect. The `DOCKER_GID` build arg is only the placeholder the group is created with and does not need to match anything.

This relies on the passwordless sudo the dev user has. If you run the image under a hardened runtime that sets `no-new-privileges` or drops `CAP_SETUID`/`CAP_SETGID`, the re-exec fails; pass `--group-add $(stat -c %g /var/run/docker.sock)` to `docker run` instead.

Note the Testcontainers images your tests pull (Postgres, Kafka, ...) must also exist in your internal registry, since the air-gapped daemon can't reach Docker Hub.

## Refreshing the bundle

Re-run `./fetch.sh` on the connected machine. The Thrift compile is cached by BuildKit, so subsequent runs only re-download RPMs/Maven and re-export — fast.
