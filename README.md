# Development images

Reusable development environments for engineers and coding agents, built on
AlmaLinux 10. Containers run as `dev`, use Zsh with Oh My Zsh and the `ys` theme,
and keep installed tools outside mounted project directories.

The repository is being rebuilt in validated milestones. It provides `dev-base`
and four Python development variants with native wheel tooling, plus a Boost 1.90
compatibility target. The full family and acceptance criteria are defined in
[requirements](docs/REQUIREMENTS.md); current progress is in the
[implementation plan](docs/IMPLEMENTATION-PLAN.md).

## Build an image

From the repository root, with Docker Engine and Buildx:

```sh
docker buildx bake dev-base --load
```

This builds the `dev-base` stage in `Dockerfile` for your machine's native Linux
architecture and loads `dev-base:0.2.0` into your local Docker image store.
It does not publish anything. The same build without Bake is:

```sh
docker buildx build --target dev-base --tag dev-base:0.2.0 --load .
```

`--target` selects a named Dockerfile stage. `--tag` names the resulting image.
`--load` makes it available to `docker run`. The final `.` is the build context;
`.dockerignore` admits only the Dockerfile and installation modules.

To build amd64 on an arm64 machine, select the platform explicitly and use a
separate local tag:

```sh
docker buildx build --target dev-base --platform linux/amd64 \
  --tag dev-base:0.2.0-amd64 --load .
```

That build may use emulation. A successful emulated test does not establish
compatibility with every amd64 CPU. The base image and Dockerfile frontend are
pinned by digest; external component versions/checksums live in `modules/versions/`.

Release metadata can be supplied without rerunning installation layers:

```sh
SOURCE_REVISION="$(git rev-parse HEAD)" docker buildx bake dev-base --load
```

With direct Buildx, pass `--build-arg SOURCE_REVISION="$(git rev-parse HEAD)"`
and `--build-arg IMAGE_VERSION=0.2.0`. The revision identifies the committed
source; local uncommitted edits are not represented by that SHA. The default
revision label is `uncommitted`.

## Python images

Build all four native-platform variants, or select one:

```sh
docker buildx bake python --load
docker buildx bake dev-python315-nogil --load
```

| Bake target | Local image | CPython |
|---|---|---|
| `dev-python314` | `dev-python:3.14-0.2.0` | 3.14.11, GIL |
| `dev-python314-nogil` | `dev-python:3.14-nogil-0.2.0` | 3.14.11, free-threaded |
| `dev-python315` | `dev-python:3.15-0.2.0` | 3.15.3, GIL |
| `dev-python315-nogil` | `dev-python:3.15-nogil-0.2.0` | 3.15.3, free-threaded |

These are development images; version tags do not repeat `dev`. Latest patch
releases were resolved on 2026-12-13 and pinned with SHA256, rather than selected
anew during each build. Image release `0.2.0` is separate from the Python version.
The four default variants passed offline tests at release `0.1.0`. Release
`0.2.0` is currently validated for `dev-base` and the Python 3.14 / Boost 1.90
compatibility target on native arm64 and emulated amd64; the other Python
variants have not been rebuilt and validated for `0.2.0`.
Local amd64 validation tags append `-amd64`; add `--platform linux/amd64` and
that tag suffix to the direct build below when building amd64 on an arm64 host.

The direct build for the last variant is:

```sh
docker buildx build --target dev-python \
  --build-arg PYTHON_VERSION=3.15 --build-arg PYTHON_VARIANT=nogil \
  --tag dev-python:3.15-nogil-0.2.0 --load .
```

The four default variants contain shared CPython under `/opt/python`, matching Boost.Python
and Boost 1.93.0 headers/shared libraries under `/opt/boost`, and Thrift 0.25.0
compiler, C++ headers/shared libraries and Python runtime. GCC/G++/Fortran,
Clang, CMake/Ninja/Meson, Autotools, pkg-config, ccache, GDB/LLDB and native
diagnostic tools remain installed. Native dependencies include OpenSSL, ICU,
XML, compression libraries, BLAS/LAPACK and the C++/Fortran runtimes; x86_64 also
includes libquadmath. The dynamic linker is configured during the build.

Boost.Container 1.93 is header-only, including its PMR allocators; upstream no
longer produces `libboost_container.so`. The wheel fixture compiles and uses its
PMR vector. Wheels need matching Boost SONAMEs and the correct Python ABI.

For existing CPython 3.14 GIL wheels linked to Boost 1.90.0, build the explicit
compatibility target. The four default targets continue to select Boost 1.93.0:

```sh
docker buildx bake dev-python314-boost190 --load
# On an arm64 host, build the amd64 image under a separate tag:
TAG_SUFFIX=-amd64 docker buildx bake dev-python314-boost190 --load --set '*.platform=linux/amd64'
```

This produces `dev-python:3.14-boost1.90-0.2.0` (or the `-amd64` tag), with
CPython 3.14.11, Boost.Python and the required shared Boost 1.90.0 components, including
Program Options, Thread, Regex, Graph, Container, Atomic, Chrono and Date Time.
XML, LAPACK and the other native dependencies are installed by the same shared
module. The [Boost archive checksum](https://archives.boost.io/release/1.90.0/source/boost_1_90_0.tar.bz2.json)
is pinned in `modules/versions/cpp.env`. This target uses ordinary GIL-enabled
Python; Boost 1.90.0 lacks the module no-GIL API used by the default targets.
Run its offline smoke test with:

```sh
docker run --rm --network none \
  --mount type=bind,source="$PWD/tests",target=/checks,readonly \
  dev-python:3.14-boost1.90-0.2.0 bash /checks/python.sh
```

`python`, `python3` and `pip` use the selected CPython. Supplied Python development
tools live in `/opt/python-tools`, a separate venv using that same interpreter.
Its bin directory is excluded from PATH. uv/uvx, Ruff, ty, pre-commit, tox, nox
and Twine are exposed globally. pytest, mypy, IPython, coverage, Cython, build,
pip-audit and auditwheel require an explicit invocation such as
`python-tools -m auditwheel show dist/*.whl` for an ad hoc task.
Native backends include setuptools/wheel, meson-python, scikit-build-core and
pybind11. The complete direct/transitive package set and hashes are in
`modules/python-tools.lock`; `python-tools` invokes that environment explicitly.
No Git hook is activated automatically.
The matching Thrift Python runtime is available through `python-tools`; projects
declare their own `thrift` dependency.

To deliberately refresh tool pins, run from the repository root inside a Python
image with the repository mounted writable:

```sh
uv pip compile modules/python-tools.in --upgrade --universal --python-version 3.14 \
  --generate-hashes --no-header --no-annotate -o modules/python-tools.lock
```

Then rebuild and test all four variants. uv is installed as a standalone binary;
its version and architecture checksums are in `modules/versions/python-tools.env`.

Create a project environment with `uv venv --python /opt/python/bin/python3 .venv`
and declare project, test and build dependencies in its manifests. A project
installs its own pytest/mypy/IPython and runs them with its own interpreter;
without that declaration/install, those commands do not fall back to the image.
Generic `pip`/`pip3` use the current `python`; an unseeded project venv reports
its missing pip instead of installing into the image interpreter.
Supplied libraries are not inherited by a fresh venv. For an ad hoc build using the supplied
backends, use `python-tools -m build --no-isolation`. Data/scientific Python
libraries belong to the later `dev-data` milestone.

Test a built variant offline:

```sh
docker run --rm --network none \
  --mount type=bind,source="$PWD/tests",target=/checks,readonly \
  dev-python:3.15-nogil-0.2.0 bash /checks/python.sh
```

The test builds a Boost.Python wheel, installs it into a clean venv and calls its
C++ function, checks shared-library resolution and GIL state after import, then
generates/round-trips Thrift data in C++ and Python. It first rejects an undeclared
project pytest, then resolves the fixture's declared test group using only
prepositioned wheels and runs pytest in that project venv. Free-threaded extensions need
the correct ABI and an explicit no-GIL declaration; a GIL wheel cannot be reused
unchanged. The image does not force `PYTHON_GIL=0` to hide an incompatible module.
For free-threaded images, the fixture enables Boost 1.93's variadic module API
with `HAS_CXX11` and uses `mod_gil_not_used`; see
`tests/fixtures/python-native/setup.py` and `native.cpp`.
AlmaLinux 10 builds do not by themselves guarantee compatibility with older
glibc runtimes; inspect and test wheels for their intended deployment platform.

## Understand and change the build

1. `Dockerfile` shows the stages, their parents and the commands they run.
2. `modules/base.sh` installs common RPMs, verified shell components and the user.
3. `modules/shell.zsh` configures interactive terminals. Script commands use PATH
   directly and do not depend on this file.
4. `modules/inventory.py` checks required commands and records installed tools
   and versions in `/etc/dev-environment/`.
5. `docker-bake.hcl` supplies convenient target names and local image tags.

External versions/revisions and SHA256 pins are grouped in `modules/versions/`:
`base.env`, `cpp.env`, `python.env`, `python-tools.env`, `docker.env`. View the releases with:

```sh
rg '_(VERSION|REVISION)=' modules/versions
```

Each build step mounts only its module's pin file. Updating uv leaves the
expensive C++/CPython layers cached. Bake uses Python series selectors, so patch
versions are not duplicated in Bake or installation scripts. Exact pinned patch
versions remain accepted by direct Buildx builds. Base/frontend digests stay in
the Dockerfile; Python packages keep their standard `.in`/`.lock` files.

To change a tool, update its pin/checksum file and installation logic if needed,
rebuild, then run the matrix. To add an image,
add a named Dockerfile stage and a Bake target. Reuse a capability's script
instead of copying its installation commands.

Change interactive preferences through runtime settings or your `.zshrc`; for
example, `docker run --rm -it -e EDITOR=nano dev-base:0.2.0` needs no second
base image.

The [technical specification](docs/TECHNICAL-SPEC.md) explains the image graph,
toolbox isolation and compatibility decisions.

## Run and test

Build the six targets for the native platform, then (on an arm64 host) amd64:

```sh
docker buildx bake dev-base python dev-python314-boost190 --load
TAG_SUFFIX=-amd64 docker buildx bake dev-base python dev-python314-boost190 --load --set '*.platform=linux/amd64'
```

Run the full twelve-image matrix with one command:

```sh
bash tests/run.sh 0.2.0
```

Use `bash tests/run.sh 0.2.0 arm64` or `amd64` for one architecture. Native tags
have no architecture suffix; other-platform tags append `-<architecture>`.
The runner checks local image architecture, never pulls images, reports each
case and exits nonzero if any test fails. Logs go to `dist/test-results/`, or
`TEST_LOG_DIR`. Native and emulated runs are labelled separately.

Python cases include a loopback-only HTTPS index with a generated test CA.
Untrusted certificates must fail first; after the CA is imported into that
disposable container's system store, curl, CPython ssl, pip, uv and Requests must
succeed, while a hostname mismatch must still fail. Test clients run as the image
user. This checks CA integration; actual corporate repository/index contents
still require validation against supplied approved mirrors.

```sh
docker run --rm -it \
  --mount type=bind,source="$PWD",target=/work \
  dev-base:0.2.0

docker run --rm --network none \
  --mount type=bind,source="$PWD/tests",target=/checks,readonly \
  dev-base:0.2.0 bash /checks/base.sh
```

The default user has no sudo access. No host home, Docker socket or credentials
are mounted automatically. `/work` is the project workspace; `/local` is the
container user's writable home. Tool installations under `/opt` and
`/usr/local/bin` survive mounts over either directory. System-wide interactive
shell configuration also works with an initially empty writable home mount.

On Linux, match bind-mount ownership using Dev Containers UID mapping or build
arguments:

```sh
docker buildx build --target dev-base --tag dev-base:0.2.0 --load \
  --build-arg USER_UID="$(id -u)" --build-arg USER_GID="$(id -g)" .
```

`USERNAME` defaults to `dev`. A conflicting username/UID fails clearly; an
existing group with the requested GID is reused. Optional persistent home mounts
should use a directory dedicated to the project, owned by the container user.
The container does not change ownership of host files at startup.

## Docker from a Dev Container

Release `0.2.0` restores Docker CLI 29.10.2, Compose 5.8.1 and Buildx 0.39.1.
The common installer is `modules/docker.sh`, with checksummed and signature-checked
[official AlmaLinux 10 client RPMs](https://docs.docker.com/engine/install/almalinux/)
pinned in `modules/versions/docker.env`.
It runs before inventory in each final image, so client updates reuse the C++
and CPython installation layers. The image supplies clients; daemon access is
configured explicitly by the consuming project.

For a Linux/WSL host with Docker, copy the files from
[the opt-in example](examples/docker-devcontainer/devcontainer.json) into the
project's `.devcontainer/` directory. Copy `.env.example` to `.env` beside
`compose.yaml`, set `DOCKER_SOCKET_PATH` to the host socket, and set
`DOCKER_SOCKET_GID` to the numeric result of this command on that host:

```sh
stat -c '%g' /var/run/docker.sock
```

For an existing Compose project, add the example's `group_add` to its actual
development service and use the new image tag. Remove an old startup hook such
as `sudo chmod 666 /var/run/docker.sock`. Supplementary group access preserves
the socket's owner/mode and works even if that GID has another name inside the
container. No sudo or privileged runtime flag is needed. Recreate the Dev
Container after changing its groups. Access to this socket lets the container
control the host Docker daemon; the normal example mounts no socket.

Run the explicit integration test against a local Unix-socket daemon with:

```sh
bash tests/docker.sh dev-python:3.14-boost1.90-0.2.0-amd64
```

The test creates a temporary `0660` relay socket owned by another UID and a
different GID. Access must fail without the supplementary group and pass with
it, including `docker exec --user dev`, Compose configuration, a preloaded
sibling container and an offline Buildx build. The upstream socket is mounted
read-only and its owner/mode are checked before and after. Only the test's own
containers, volume and fixture image are removed.

## VS Code and agents

Copy [the Dev Container example](examples/devcontainer/devcontainer.json) into
your project's `.devcontainer/devcontainer.json`. Build/load the image first.
The example requests Docker's init with `"init": true`, selects Zsh for terminals
and asks Dev Containers to map the remote UID where supported. Dev Containers
overrides the image command/entrypoint to keep the container running; its default
workspace mount is `/workspaces/<project-name>`. Direct `docker run` uses the
image's tini and `/work`. The example mounts no additional host resources and
installs no Features or extensions.

VS Code Server and optional VSIX files need separate provisioning in restricted
environments; baking image tools does not supply them. The
[agent guidance example](examples/AGENTS.md) points consumers to the installed
capability inventory. No particular agent is installed or required.

## Sources and reproducibility

Connected builds use AlmaLinux repositories, CRB and EPEL plus checksum-verified
upstream shell artifacts. Installed RPM NEVRAs are recorded in `versions.json`.
RPM repositories remain mutable until a controlled snapshot or archived package
set is supplied; this development tag is not a reproducible release candidate.

For an approved mirror configuration, provide a private base reference, the
BuildKit frontend in the builder's trusted registry/cache, a DNF `.repo` file
covering all required packages and keys, and an artifact mirror containing the
exact filenames/checksums in `modules/base.sh`:

```sh
docker buildx build --target dev-base --tag dev-base:0.2.0 --load \
  --build-arg BASE_IMAGE=registry.example/almalinux:10 \
  --build-arg SOURCE_MODE=restricted \
  --build-arg ARTIFACT_MIRROR=https://artifacts.example/dev-base \
  --secret id=repositories.repo,src=/path/to/approved.repo .
```

Restricted installation reads only the supplied repository configuration and
uses only the supplied artifact mirror, with no public fallback. This does not
provision the base/frontend or make a build air-gapped by itself. Use digest-pinned
private base/frontend references for releases. Internal-source builds remain
unverified until those sources are supplied.

Python builds additionally use the versioned artifacts in `modules/cpp.sh`,
`modules/python.sh`, `modules/python-tools.sh` and `modules/docker.sh`. Restricted Python builds also
require `--secret id=python-index,src=/path/to/index-url.txt`: one approved Python
index URL, optionally with credentials. Only that index is used; PyPI is not a
fallback. The index must provide the locked wheels/source distributions for the
selected Python ABI and architecture. Native sources use locked build backends
without fetching extra build dependencies. Credentials are not written to
inventory or image metadata.

An optional PEM CA bundle can be supplied with
`--secret id=corporate-ca,src=/path/to/ca.pem`. The host and builder may also need
their own trust configuration. Keep credentials out of build arguments and image
layers; authenticated mirror workflows require separate validation.
