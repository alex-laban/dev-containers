# Technical specification

Status: implementation authorized; build the replacement in validated milestones.
The owner-controlled [requirements](REQUIREMENTS.md) define the product scope.

## Design rule

An engineer should be able to follow the build from the README to the Dockerfile,
then to the installation command. Keep one implementation of each capability.
Use standard Docker, shell and package-manager features. Do not add a plugin
system, generic installer framework, Dockerfile generator or duplicate build path.

## Repository

| Path | Responsibility |
|---|---|
| `Dockerfile` | Named image stages and their installation order |
| `docker-bake.hcl` | Image names, tags, platform selection and build groups |
| `modules/` | Plain installation scripts, dependency locks and runtime configuration |
| `modules/versions/` | External component release/revision and SHA256 pins, grouped by installer |
| `tests/` | Offline smoke tests and small deterministic fixtures |
| `examples/` | Minimal Dev Container configuration and downstream agent guidance |
| `docs/` | Requirements, this design, implementation status and usage details |
| `dist/` | Generated image archives, inventories, SBOMs and prepared dependency sets; ignored by Git |

Create files and directories when their implementation needs them. External
component pins live in plain sourced `.env` files under `modules/versions/`.
Each installation step mounts only its own pin file: an uv update must not
invalidate the Boost/CPython build cache. Base/frontend digests stay visible in
the Dockerfile; Python package versions/hashes use the standard requirements lock.
There is no pin-file parser or generated Dockerfile. Release reports are generated
artifacts, not another manually maintained tool list.

`modules/docker.sh` is the shared client installer for final base and language
images. It downloads exact official AlmaLinux 10 RPMs with architecture-specific
SHA256 pins, imports the pinned Docker RPM signing key and checks signatures.
Client installation happens after the expensive language layers and before
final inventory. This preserves compiler/interpreter caches while keeping the
same required client capability in each published image. It installs CLI,
Compose and Buildx, without a Docker daemon or sudo.

## Build flow

One multi-stage Dockerfile defines the image family:

```text
AlmaLinux 10
  └─ base-runtime
       ├─ dev-base
       ├─ python-native ─ dev-python (four variants) ─ dev-data
       ├─ dev-node
       ├─ dev-java
       ├─ dev-cpp
       ├─ dev-rust
       ├─ dev-go
       ├─ dev-k8s
       └─ dev-all (the same approved modules, in explicit dependency order)
```

Every final image inherits the common `base-runtime` stage; `dev-base` adds its
inventory and release labels. Final metadata is kept out of shared installation
stages so a source-revision change cannot invalidate their caches.
A capability's installation script is used
by both its specialized stage and `dev-all`. Copy only named build outputs from
builder stages, never complete filesystems. Run system installation as root and
restore the development user in each final stage.

Bake selects ordinary Dockerfile targets. It does not require a previously loaded
or published `dev-base`. Document both the short Bake command and its direct
`docker buildx build --target ... --load` equivalent. Local builds use the native
platform. Publishing and multi-platform release export are separate, explicit
operations; no publish runs as a consequence of a local build.

Pin the upstream image by digest in the Dockerfile while retaining an overridable
base argument. On 2026-12-13, the official `docker.io/library/almalinux:10` index
resolved to `sha256:ccf217024b3d5e268cc208d1edb384a1edee6359370cf6ea1ecbc42254e57375`
with `linux/amd64` and `linux/arm64/v8` manifests. Native arm64 and emulated amd64
base builds/tests subsequently passed; see the implementation plan for evidence.
Check CPU compatibility when selecting the amd64 variant.

## Runtime and compatibility

Retain the proven `dev` user, `/local` home and `/work` workspace. Keep installed
toolchains and Oh My Zsh under `/opt`, so mounting home or workspace cannot hide
them. Username and UID/GID are build parameters; reject a conflicting user ID
clearly and reuse an existing group with the requested group ID where safe.

Retain Zsh, Oh My Zsh, the `ys` theme, disabled shell updates and init/reaping.
Pin shell framework and plugin revisions. Load integrations only when the tool
exists. PATH and language executables must work without interactive shell setup.
Keep shell configuration available with an initially empty mounted home.

Keep normal startup non-root. Docker CLI and Compose are required common
capabilities of the base and every derived image. Preserve the verified external
Docker workflow: the development user can use an explicitly configured daemon
and launch sibling containers, with host socket GID differences handled by the
opt-in runtime configuration. Validate it separately from normal no-socket
startup; installation of the CLI alone does not establish daemon access.
Use supplementary group access while preserving host socket ownership and mode;
the integration check must exercise restrictive permissions such as `0660`.
The explicit Compose example supplies the actual host GID through `group_add`.
`tests/docker.sh` uses a test-only full-duplex relay to an external daemon, with
its own root-owned `0660` socket and a different GID. It verifies denied access
without the group, positive access after `docker exec --user`, sibling launch
and an offline Buildx build. It does not modify the host socket owner or mode.
Sudo permissions follow FR-09; the current images do not provide sudo.
The default example mounts only the project workspace.
An optional persistent home is a project-specific directory supplied by its
owner; no automatic host-home mount or storage rearrangement. Linux bind-mount
ownership is addressed through build UID/GID or Dev Containers UID mapping.

Existing consumers must check their image name/tag, `remoteUser`, `containerUser`,
Compose `user`, platform and mounts when migrating. Do not claim compatibility
with a downstream project whose configuration and startup were not tested.

## Toolchains and toolbox

Select supported language releases after checking sources, native dependencies
and both architectures. Historical version-specific Dockerfiles do not define
the new release matrix. Preserve verified download checks, multi-stage builds,
shared-library validation and native-extension fixtures where applicable.

Project Python environments live in project `.venv` directories. General-purpose
libraries live in `/opt/toolbox/venv`, invoked explicitly with `toolbox-python`.
Do not set a global project environment, inject toolbox site-packages or make
project synchronization alter the toolbox. Lock direct and transitive Python
dependencies. Install Node CLI dependencies during the image build and prevent
the tested basic workflows from downloading tools on first use.

Each capability needs a real offline workflow test. Examples include compiling a
small program, importing a compiled extension, analyzing a local CSV, converting
a document or rendering a diagram. A version command alone proves discovery,
not that the capability works. Keep toolbox-isolation and clean-project tests
separate from the downstream application's own tests.

Generate or validate `/etc/dev-environment/{capabilities.md,tools.json,versions.json}`
against installed commands and versions. A small script is sufficient; there is
no runtime tool registry or agent dependency.

## Dependency sources and releases

The Python milestone uses a shared native installation stage (`modules/cpp.sh`)
and one CPython/Boost.Python script (`modules/python.sh`) parameterized by
`PYTHON_VERSION` (series or the exact pinned release) and `PYTHON_VARIANT=gil|nogil`.
Bake selects the series; `modules/versions/python.env` selects the patch release.
The explicit `dev-python314-boost190` target selects the second pinned Boost
release, 1.90.0, for existing CPython 3.14 GIL wheels. It reuses the same native
and Python installation scripts. Default targets retain Boost 1.93.0 and their
no-GIL API; Boost 1.90 is not offered for free-threaded builds. Tests load exact
versioned Boost SONAMEs and exercise Program Options and Container PMR in a wheel.
`modules/sources.sh` centralizes
the source/mirror/checksum mechanism used by all three installers. Python Bake
targets share native build results for the same Boost release without requiring
a separately loaded image.
Installed Python dev tools use the selected interpreter in `/opt/python-tools`,
with a hash-locked dependency set. Its bin directory is excluded from PATH.
Only uv/uvx, Ruff, ty, pre-commit, tox, nox and Twine are exposed globally;
interpreter-bound tools require an explicit invocation through `python-tools`
or installation in a project's own environment. Inventory records explicit paths
for tools outside PATH. The project fixture declares a test dependency group,
resolves it from a prepositioned hash-checked wheel set and executes its own
pytest without PYTHONPATH overrides. An undeclared pytest must fail first.

`tests/run.sh` runs six image/script pairs on both supported architectures,
checks local image architecture, disables runtime network/pulls and returns
failure if any case fails. Its summary distinguishes native and emulated runs.
Python cases also run a separate loopback HTTPS fixture with a generated CA;
only that disposable container's trust store is modified, while clients run as
the image's normal user. This does not establish corporate mirror availability.

Connected and restricted builds use the same installation logic with explicit
source inputs. Restricted configuration must disable public repositories and
fallbacks. Use BuildKit secrets for credentials, optional CA inputs and verified
TLS; never bake proxy credentials or tokens into arguments, layers or logs.
uv uses the system trust store (`UV_SYSTEM_CERTS=1`); Requests-based clients use
the system CA bundle (`REQUESTS_CA_BUNDLE`). Apache Thrift source URLs use the
permanent Apache archive rather than the current-release download directory.

Offline runtime and offline image builds are different checks. An offline build
requires the base, build frontend, RPMs, language dependencies and external
artifacts in advance. Identify that set by release and architecture. Do not reuse
old UBI 8 bundles for AlmaLinux 10.

Pin verified external releases and checksums. Capture installed RPM NEVRAs and
repository identities; until an archived package set or controlled snapshot is
available, explicitly report mutable RPM inputs. Scope build caches by target
architecture and tool version; a clean build must work without old caches.

Release candidates include source revision, declared platforms, installed-version
reports, SBOM and vulnerability-scan results. Unknown internal mirrors, registry
namespace, CI and credentials remain configuration prerequisites; do not invent
them or describe their unexecuted checks as passing.

## Replacement policy

Keep the new working tree free of superseded Dockerfiles, scripts, old examples,
vendored UBI packages and abandoned environment/Jupyter drafts. The owner has
authorized removing those files rather than maintaining both implementations.
Do not create a `legacy/` directory. Git history holds tracked historical source.
The transition is explicit: the new repository initially builds only the validated
base; specialized images become available as their milestones pass. Existing
Docker images, volumes and host data outside this repository are not removed.

Preserve these concrete mechanisms when porting the remaining capabilities:

- Shared CPython and explicit dynamic-linker configuration; Boost built for the
  selected interpreter; native-library checks for ICU, BLAS/LAPACK and the C++
  runtime; a compiled Boost.Python fixture that is actually imported and called.
- Verified Rust component archives installed outside home, with writable per-user
  Cargo caches; offline Cargo/rustfmt/Clippy tests.
- Java compilation, CGO, CMake/Ninja/ccache, sanitizers, GDB symbol inspection,
  Autotools and Thrift round-trip fixtures. Preposition Maven plugins for offline
  validation instead of inheriting the old test's first-run network requirement.

Revalidate these on AlmaLinux 10. Existing version-specific recipes and UBI RPMs
are historical inputs, not an additional supported build interface.

## References

- [Docker multi-stage builds](https://docs.docker.com/build/building/multi-stage/)
- [Docker Buildx Bake](https://docs.docker.com/build/bake/)
- [AlmaLinux container images](https://github.com/AlmaLinux/container-images)
