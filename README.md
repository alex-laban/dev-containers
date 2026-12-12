# Dev-container images on UBI 8

The current corporate release targets **Docker Engine inside WSL, `linux/amd64`**.
Build online, then transfer the images or push them to the internal registry.
The dev container uses the WSL host's Engine through `/var/run/docker.sock`.

## Corporate release 2.1

| Image | Runtime | Recipe |
|---|---|---|
| `base-dev:2.1` | UBI 8.10, user `dev`, HOME `/local`, zsh, Docker CLI/Compose, tini, yq | `base.dockerfile` |
| `dev-jdk21:2.1` | Temurin OpenJDK **21.0.13.1+2**, Maven 3.10.2, Kotlin 2.5.0, Thrift 0.22.0 | `dev-jdk21.df` |
| `dev-py3.14:2.1` | Python **3.14.10**, GIL enabled | `dev-py3.14.df` |
| `dev-py3.14-nogil:2.1` | Python **3.14.10**, free-threaded | `dev-py3.14-nogil.df` |
| `dev-py3.15:2.1` | Python **3.15.2**, GIL enabled | `dev-py3.15.df` |
| `dev-py3.15-nogil:2.1` | Python **3.15.2**, free-threaded | `dev-py3.15-nogil.df` |
| `dev-all:2.1` | Python 3.15 GIL, JDK 25, Maven, Thrift, Go, Rust, GCC toolchain | `dev-all.df` |

These are the stable Python patch releases checked on 2026-12-07. Versions and
source checksums are pinned in the recipes; the `2.1` tags do not float to a new
Python release during a later build.

The four focused Python images contain the same WDW-based tools, pinned with their
transitive dependencies in `python-tools.requirements.txt`:

- uv **0.13.13**, Ruff **0.17.6**, ty **1.3.0**, just **1.59.0**, prek **0.6.1**;
- pytest **9.2.0**, pytest-asyncio **1.5.0**, pytest-xdist **3.8.0**, coverage **7.18.0**;
- hatchling **1.33.0**, editables **0.6**, import-linter **2.17**, pip **26.3**, Thrift **0.22.0**;
- Node.js 22, npm and httpyac 6.16.7.

The interpreters live under `/opt/python/3.14`, `/opt/python/3.14-nogil`,
`/opt/python/3.15`, and `/opt/python/3.15-nogil`. `python`, `python3`, `pip`, and
`pip3` on PATH select that image's interpreter. CPython build tools stay in the
builder stage; the development images contain the installed interpreter and
runtime libraries.

Release 2.1 adds runtime dependencies for native C++ wheels:

- CPython is built with `--enable-shared`; its matching `libpython3.14.so.1.0`,
  `libpython3.15.so.1.0`, or free-threaded `libpython3.14t.so.1.0` /
  `libpython3.15t.so.1.0` is registered with the dynamic linker.
- Boost **1.90.0** is built from a checksum-verified upstream archive on UBI 8,
  separately for each interpreter. Shared libraries include Python,
  program_options, thread, regex (with ICU), graph, serialization, atomic,
  chrono, date_time, and container. They live under `/opt/boost/1.90.0/lib`
  and are registered with the dynamic linker.
- The images install libstdc++, libgcc, libxml2, libgfortran, libquadmath and ICU
  from UBI. BLAS and LAPACK **3.8.0-8.el8** come from fixed CentOS Stream 8
  vault RPM URLs, because these packages are absent from the UBI repositories.
  `ldd` and `readelf` are available for diagnosing wheel dependencies.

Use a wheel built for the image's CPython version, ABI and `linux/amd64`.
A normal CPython 3.14 wheel does not become compatible with Python 3.15 or a
free-threaded interpreter by installing these libraries. Boost.Python 1.90
does not declare free-threading support: importing an extension in a nogil
image can enable the GIL. The build checks compile and import a small
Boost.Python extension; the application's actual wheel must be checked too.

Other `dev-jdk*.df` / `dev-py*.df` recipes remain available. The older offline
JDK 8/11 images and their vendored RPMs are described in
[airgap/README.md](airgap/README.md). `java25.dockerfile` and `py314.dockerfile`
are the separate Debian lineage.

## Combined development image (`dev-all.df`)

`dev-all:2.1` extends `dev-py3.15:2.1`, including its shared CPython, Boost 1.90
and native wheel dependencies. It adds these stable tools, checked on
**2026-12-11** and pinned in the recipe:

| Tool | Version |
|---|---|
| Python, GIL enabled | 3.15.2 |
| Eclipse Temurin JDK | 25.0.5.1+2 |
| Apache Maven | 3.10.3 |
| Apache Thrift compiler, C++ and Python runtimes | 0.25.0 |
| Go | 1.27.5 |
| Rust toolchain, including Cargo, rustfmt, Clippy, rust-analyzer | 1.100.1 |
| GCC / G++ | 16.2.1, GCC Toolset 16 for UBI 8 |
| uv / Ruff / ty | 0.13.14 / 0.17.7 / 1.4.0 |
| CMake / Ninja / ccache | 4.5.1 / 1.13.2 / 4.14.4 |

The C/C++ toolchain includes the matching Toolset 16 Binutils (2.46) and GDB
(17.2), development headers, AddressSanitizer and UndefinedBehaviorSanitizer,
plus UBI's Make, Autoconf, Automake, Libtool and pkg-config. Flex comes from a
fixed CentOS Stream 8 vault RPM URL; Bison 3.8.2 is built from verified GNU
sources because Thrift 0.25 requires options absent from EL8's Bison. GCC is already on PATH;
terminals and build commands do not require `scl enable`.
Boost 1.90 headers match the inherited libraries; `BOOST_ROOT`,
`CMAKE_PREFIX_PATH` and `CPATH` expose them to CMake and compiler commands.

JDK, Maven, Go, ccache, Thrift sources and the selected Rust components are
checked against pinned upstream checksums. Rust lives under `/opt/rust`, Go
under `/opt/go`, and Thrift (including C++ headers/libraries and pkg-config
metadata) under `/opt/thrift`. These installed tools remain available when
`/local` is mounted. Cargo, Go and Maven keep their normal per-user caches
under `/local`.
Commands installed with `cargo install` or `go install` are also on PATH.

Build after the Python 3.15 image exists:

```bash
docker buildx build --load --platform linux/amd64 --provenance=false --sbom=false \
    -f dev-all.df -t dev-all:2.1 .
```

The existing `examples/corporate-python` Dev Container configuration works
with this image by setting `DEV_IMAGE=dev-all:2.1` in its `.env`.

`tests/smoke-all.sh` checks Java/Maven compilation, Go with CGO, offline Cargo
tests plus rustfmt/Clippy, C++23 with CMake/Ninja/ccache, sanitizer execution,
GDB debug-symbol reading, Autotools/Make and a Thrift C++ round trip. It also
compiles and imports a Boost.Python extension with GCC 16 and runs the shared
Python checks with Thrift 0.25. The Maven smoke test needs
Maven Central or a configured corporate mirror on its first run. GDB symbol
reading is tested without ptrace so the check can run under amd64 emulation;
interactive debugging is a separate host capability.

## The base image (`base.dockerfile`)

Everything every dev container shares:

- **Non-root user** (`USERNAME` build arg, default `dev`, UID/GID 1000) with
  **passwordless sudo** (`NOPASSWD:SETENV`).
- **HOME = `/local`** — designed to be a **host bind mount** (vscode-server lives
  there and survives container recreation).
- **zsh + oh-my-zsh**: theme `ys`, plugins `git docker docker-compose kubectl`.
  The framework is in `/opt/oh-my-zsh` (deliberately outside `/local` so a mount
  can't shadow it); the `.zshrc` is seeded via `/etc/skel`.
- **docker CLI + compose plugin** with runtime socket-GID alignment (below) —
  `docker info` / `docker ps` work against the mounted host socket on any host.
- **tini as PID 1** (signal forwarding, zombie reaping — needed for Testcontainers).
- **Locale** `en_US.UTF-8` (`glibc-langpack-en`).
- Tooling: curl wget zip unzip vim nano less tree file procps-ng iproute net-tools
  lsof strace jq yq git ca-certificates.
- `tree` is the one tool absent from all UBI 8 repos — its RPM comes from the
  CentOS Stream 8 vault (binary-compatible with UBI 8).

### Build and verify

From the repository root, on a connected machine with Docker Engine and buildx:

```bash
./build-corporate.sh
```

The script builds all seven images, including the base, for **`linux/amd64`**, with
`--provenance=false --sbom=false`, then runs integration checks with the host's
Docker socket mounted. `BUILD_JOBS=2` limits each CPython compilation's memory
use. Local overrides do not need to appear in Git:

```bash
DEV_USER=dev DEV_UID=1000 DEV_GID=1000 IMAGE_TAG=2.1 ./build-corporate.sh
```

To build one image after the base exists:

```bash
docker buildx build --load --platform linux/amd64 --provenance=false --sbom=false \
    -f dev-py3.15-nogil.df -t dev-py3.15-nogil:2.1 .
```

`./check-corporate-images.sh` repeats the runtime checks without rebuilding.
It checks the non-root user, Docker socket access after the GID fix, PATH after
sudo re-exec, the Python version and actual GIL state, offline uv sync without a
venv, Ruff/ty/pytest/coverage, wheel builds, and Thrift generation/serialization.
The Python builds also import a compiled Boost.Python extension, and the
runtime checks load shared Python, Boost, BLAS/LAPACK and their dependencies.
The Java check compiles and runs Java and Kotlin programs.

The Docker CLI currently resolves to **26.1.3** from the CentOS 8 Docker
repository. It is not the latest upstream CLI; the socket/API integration is
checked against the available Engine. Vendored RPM snapshots are refreshed
separately from `airgap/fetch*.sh`.

## Runtime

Typical run (dev container):

```bash
docker run -it \
    -v /path/on/host/home:/local \
    -v /var/run/docker.sock:/var/run/docker.sock \
    dev-jdk21:2.1
```

### Entrypoint chain (do not override)

```
tini (PID 1) → dev-entrypoint.sh → docker-entrypoint.sh → CMD (zsh)
```

- `dev-entrypoint.sh` — the `/local` mount shadows the image's home, so on start it
  fixes the mount's **top-level** ownership (never recurses into host files) and
  seeds any dotfile missing from `/etc/skel` (never overwrites existing ones — your
  customizations survive).
- `docker-entrypoint.sh` — reads the GID of the mounted docker socket, aligns the
  container's `docker` group to it, re-execs as the user so the membership applies.
  **No `DOCKER_GID` build arg, no `--group-add`, no compose/devcontainer tweaks
  needed** — the host's docker GID is a host property and is handled at runtime.
  The `DOCKER_GID=999` build arg is only the placeholder the group is created with.
- In `devcontainer.json` use `"overrideCommand": false`; in compose set `command:`,
  never `entrypoint:`. VS Code opens terminals via `docker exec`, which skips the
  entrypoint — that still works because the group fix persists in `/etc/group`
  after the first start.
- Hardened runtimes that set `no-new-privileges` or drop `CAP_SETUID`/`CAP_SETGID`
  break the sudo re-exec; there (and only there) fall back to
  `--group-add $(stat -c %g /var/run/docker.sock)`.

## Python projects: WDW workflow

There is **no project `.venv` inside these containers**. Each image sets
`UV_PYTHON` and `UV_PROJECT_ENVIRONMENT` to its installed Python prefix. The
regular container user owns its `bin` and `site-packages`, so installing project
dependencies does not require sudo.

Keep project dependencies and tool settings in `pyproject.toml`, commit
`uv.lock`, and sync explicitly:

```bash
uv sync --locked --inexact --all-packages
uv run ruff check
uv run ruff format --check
uv run ty check
uv run pytest
```

For a single package, omit `--all-packages`. WDW's `just sync` uses the same
inexact sync, while `just lint`, `just test`, `just cov`, `just build` and
`just hooks` stay in each project's own `justfile`. Hook installation remains an
explicit project action (`prek install`).

`--inexact` preserves pip, Thrift and preinstalled image tools that are not in a
project's lockfile. An exact `uv sync` can remove them. `UV_NO_SYNC=1` disables
automatic sync by `uv run`/`uv add`/`uv remove`; after changing dependencies or
pulling a new lockfile, run the sync command above. `UV_PYTHON_DOWNLOADS=never`
keeps uv on the image's interpreter. A removed project dependency remains
installed until explicitly uninstalled or the container is recreated.

For VS Code on WSL, copy [examples/corporate-python](examples/corporate-python)
into the project's `.devcontainer/`. Copy `.env.example` to `.env`, set
`DEV_IMAGE` to one of the four Python images and set a project-specific WSL
home directory, for example `/home/your-user/dev_home/project`. Keep `.env` out
of Git. The example mounts `/work`, persistent `/local`, and the WSL Engine
socket, preserves the entrypoint and configures Pylance, Ruff and ty as in WDW.
The example inherits the image's `USER`; it does not set `remoteUser`,
`containerUser`, or Compose `user` separately. When migrating an existing
project to the 2.x images, remove old username overrides from these settings
(including values substituted from a local `.env`), then run **Dev Containers:
Rebuild Container**. An override naming a user absent from the image causes
`unable to find user ...: no matching entries in passwd file`. The host login
and container login can differ; bind-mount permissions depend on numeric UID/GID.
The image UID/GID stays fixed (1000 by default), preserving ownership of the
writable interpreter. If the WSL workspace owner uses another UID/GID, build
with matching `DEV_UID`/`DEV_GID` values.

Corporate indexes/proxy settings belong in runtime environment or the user's
persisted uv/pip configuration, not in the image. uv uses the system CA store
(`UV_SYSTEM_CERTS=true`); an approved corporate CA can be installed in
`/etc/pki/ca-trust/source/anchors/` followed by `update-ca-trust` in a derived
image. No internal index URL, credentials, or personal home path is baked in.
The image already runs its tools without internet; syncing additional project
packages requires their configured source or a prepared cache.

## Hard-won gotchas (read before touching the Dockerfiles)

### 1. Building amd64 images on Apple Silicon

The deployment target is `linux/amd64` (containers are Linux). In the
`base-dev` family the architecture is set by **one knob**: `--platform` on the
CLI. It selects the base layers and stamps the output index; the Dockerfiles
carry no `FROM --platform`.

Miss the flag on an arm64 Mac and you get a valid but **arm64** image — under
whatever tag you gave it, so an amd64 tag is silently replaced by an image the
target servers cannot run. Check the arch before pushing. Add
`--provenance=false --sbom=false` or buildx appends an `unknown/unknown`
attestation manifest that older tooling also chokes on.

(The air-gapped `jdk*-build.dockerfile` files still pin
`FROM --platform=${TARGET_PLATFORM}`: their RPM bundle is amd64-only. There a
missing CLI flag gives amd64 content under an arm64 manifest stamp, which
Rancher Desktop / containerd / k8s reject.)

**Verifying the arch**: `docker image inspect` reads the config and can disagree
with the index; `docker buildx imagetools inspect` can serve stale results after a
rebuild. The ground truth is what a transfer would carry:

```bash
docker save IMG | tar -xO index.json   # one manifest, no arm64 stamp, no unknown/unknown
```

A bad platform stamp lives in the **build cache** — rebuilding with corrected
flags but a warm cache re-exports the same bad index. `--no-cache` (or
`docker builder prune`) is required to re-stamp.

### 2. `sudo` silently clobbers PATH (`secure_path`)

The socket-GID re-exec goes through sudo, and sudo resets PATH to
`secure_path` (`/sbin:/bin:/usr/sbin:/usr/bin`) **even with `-E`**. That drops
`/usr/local/bin` (thrift, tini, yq), `/opt/maven/bin`, `/usr/lib/jvm/*/bin`,
`/opt/python/*/bin` — i.e. *mounting the docker socket used to break the whole
toolchain*, while everything worked without the socket. The fix is
`--preserve-env=PATH` on the sudo call (allowed by the sudoers `SETENV` tag).
It's in `docker-entrypoint.sh`; don't remove it again.

Corollary for testing: **always verify toolchains WITH the socket mounted** —
that's the mode the container actually runs in, and it's the mode that broke.

### 3. Rosetta poisons `$HOME` during emulated builds

When building amd64 on Apple Silicon, Rosetta drops a root-owned cache dir into
`$HOME` of any emulated root step. After `ENV HOME=/local` that means a root-owned
`/local/.cache`, which breaks oh-my-zsh (and anything else writing to home) for
the non-root user. Rules baked into the Dockerfiles:

- in `base.dockerfile` the user-creation RUN is the **last** RUN executed as root,
  ends with `rm -rf /local/.cache && chown -R ... /local`;
- every derived `.df` ends its last root RUN with `rm -rf /local/.cache`.

Keep it that way when adding steps.

### 4. UBI 8 package gaps

UBI's repos are a subset of RHEL's. Missing packages found so far: `tree`,
`readline-devel`, and the whole `nodejs:24` module stream (`dnf module list` shows
it, but installing fails with "filtered out by modular filtering" — 22 is the
newest stream with RPMs). The pattern for filling gaps: take the RPM from the CentOS
Stream 8 vault (`https://vault.centos.org/8-stream/...`) — binary-compatible,
same trick as bison/flex in `airgap/vendor.dockerfile`. dnf accepts the RPM URL
directly in a normal `install` transaction.

### 5. Docker Desktop disk pressure

Emulated source builds inflate the build cache fast (three CPython builds ≈ 29 GB).
Symptoms are misleading: dnf dies with "Transaction test error", shells fail with
"No space left on device", and **runtime verification of perfectly good images
fails**. Check `docker system df`, clean with `docker builder prune -af`.
Run heavy emulated builds sequentially, not in parallel.

### 6. `docker pull --platform` on an existing tag lies

If the tag already exists locally, `docker pull --platform linux/amd64` may say
"up to date" while keeping the other-arch copy, and `docker image inspect` of a
pulled *base* image reports the host-matching variant. Don't pre-pull bases when
cross-building — let the build resolve them itself.

## Verification checklist

Run per image, **with the socket mounted** (see gotcha 2):

```bash
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock IMG sh -c '
  echo "PATH: $PATH"                      # must contain /usr/local/bin + toolchain dirs
  cat /proc/1/comm                        # tini
  id -Gn                                  # includes the socket group
  docker ps --format x >/dev/null && echo "docker ps OK"
  java -version 2>&1 | head -1 || true
  mvn -v 2>/dev/null | head -1 || true
  python3 --version 2>/dev/null || true
  thrift --version 2>/dev/null || true'
# arch/manifest:
docker save IMG | tar -xO index.json
# home seeding (empty host dir):
docker run --rm -v "$(mktemp -d)":/local IMG zsh -ic 'echo "theme=$ZSH_THEME"'
```

## Air-gapped lineage

The pre-dev-container images (`alexlaban/jdk11-mvn3.6.3-thrift0.13`,
`alexlaban/jdk8-mvn3.6.3`) build fully offline from vendored bundles — flow,
transfer and rebuild instructions: [airgap/README.md](airgap/README.md).
They share `docker-entrypoint.sh` with the dev family. **Images of that lineage
tagged before the `--preserve-env=PATH` fix (jdk11 ≤ 0.4, jdk8 ≤ 0.1) carry the
PATH-clobbering bug from gotcha 2** — with the socket mounted, mvn/thrift vanish
from PATH. Rebuild them from the current `docker-entrypoint.sh` before shipping.
