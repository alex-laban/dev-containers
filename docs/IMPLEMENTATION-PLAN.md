# Implementation plan

Status: connected base and Python images were rebuilt and tested on native arm64
and emulated amd64. Review corrections for project isolation, CA handling, matrix
validation and version-pin readability are implemented. The full family is incomplete.
Release 0.2.0 restores common Docker CLI/Compose/Buildx and opt-in non-root
external-daemon access for the base and Python 3.14 / Boost 1.90 targets. Other
Python variants have not been validated at 0.2.0.
Keep each milestone small enough to explain, build and validate.
[Requirements](REQUIREMENTS.md) remain the acceptance contract;
the [technical specification](TECHNICAL-SPEC.md) describes the chosen mechanism.

## 1. Design and source verification

- Move the existing English requirements to `docs/` without changing their text;
  place repository instructions in root `AGENTS.md`.
- Keep one Dockerfile, ordinary installation scripts and a small Bake file.
- For each capability, resolve package names, supported versions, source/checksum,
  both architectures and its offline test. Record substitutions for owner review.
- Preserve the proven user/home/workspace layout and useful build/test mechanisms.
- Document direct Docker commands so the owner can build and extend images
  without learning a repository-specific framework.

Done: English design and plan written; official AlmaLinux 10 index/platforms and
the local native arm64 Docker/Buildx environment inspected.

## 2. Working base and simple build interface

- Implement `dev-base` on the pinned AlmaLinux reference.
- Resolve common RPMs and shell enhancements; pin framework/plugin sources.
- Configure non-root user, home/workspace, global PATH, Zsh/Oh My Zsh/ys and init.
- Add capability inventory, native local build target and minimal Dev Container.
- Build natively and run offline user, shell, inventory and mount checks. Then
  build/test amd64 where the available builder permits; label emulation clearly.
- Remove the old recipes, entrypoints, build wrappers, obsolete bundles/drafts and
  documentation from the working tree. Port their verified mechanisms as stated
  in the technical specification; do not retain duplicate implementations.

Acceptance: AC-01/02, relevant portions of AC-05/06/08/09/12. Actual commands and
results will be recorded here; an available builder is not evidence of a pass.

Done: one working base, build interface, inventory, offline smoke test and minimal
examples. Historical repository files and image archives removed. Existing
Docker images were kept.

## 3. Language images

Python implementation authorized on 2026-12-13: latest 3.14 and 3.15 patch
releases, each with GIL and free-threaded builds; latest Thrift, Boost/C++ wheel
build support and matching shared libraries, plus modern Python development
tools. Exact verified source pins are CPython 3.14.11 / 3.15.3, Boost 1.93.0,
Thrift 0.25.0 and uv 0.13.15. Python tool dependencies are hash-locked in
`modules/python-tools.lock`. Source URLs/checksums remain beside installation.
Tags use image release `0.1.0` without a redundant `dev` suffix.

Done: all four variants built and passed `tests/python.sh` with `--network none`
on native arm64 and emulated amd64. This covers real Boost.Python wheel
build/import, matching shared libraries, GIL state, a clean venv, Python tools
and Thrift C++/Python round trips. See the validation record below.

2026-12-15 compatibility follow-up authorized: add a separate ordinary Python
3.14 image with checksum-pinned Boost 1.90.0 for existing native wheels. Keep
all four default variants on Boost 1.93.0. Verify exact versioned SONAMEs,
including Container, with the native wheel fixture and offline runtime tests.
Validation of this new target is recorded separately below.

Implement Python, C/C++, Node, Java, Rust and Go in small validated increments.
Choose versions from verified sources; keep the installation code shared with
`dev-all`. Retain useful native-extension and shared-library tests. Add explicit
toolbox isolation and a clean project `.venv` test. Preposition fixture build
dependencies so runtime tests work with `--network none`.

Document deliberate compatibility changes from historical image releases.
Acceptance: AC-03/05/06/07 and relevant AC-09.

## 4. Data, infrastructure and general tools

Implement `dev-data`, `dev-k8s` and the document/media/data utilities required by
`dev-all`. Resolve every Appendix A item or obtain an explicit decision for an
omission/substitution. Lock Python libraries separately from project environments.
Test real local data, PDF, image, OCR, office and diagram workflows offline.

Assemble `dev-all` using the same modules; run all applicable specialized tests.
Acceptance: AC-03/04/05/06/07.

## 5. Restricted builds, release and final cleanup

Source selection, CA trust and platform handling are designed from milestone 2.
Complete their validation here with supplied approved mirrors/artifacts. Verify
no public fallback, both target architectures, release metadata, SBOM and scan.
Record exact missing inputs for any unverified environment.

Finish build/run/extend/update instructions and the agent guidance example.
Check that no superseded file, legacy directory, duplicate spec, placeholder
module or alternate build system remains. Keep generated output out of Git.
Do not alter host configuration or prune Docker data.

Acceptance: AC-08/09/10/11/12 and all remaining product requirements. Publishing,
pushing and committing require separate explicit authorization.

## Validation record

2026-12-13: Docker Engine reported `linux/arm64`; Buildx v0.39.0 used BuildKit
v0.35.1. Official base and frontend digests are pinned in `Dockerfile`.

| Executed command or check | Result |
|---|---|
| `docker buildx build --load --target dev-base --tag dev-base:0.1.0-dev --progress plain .` | Passed; native arm64 connected build, including an uncached package installation |
| `docker buildx bake dev-base --load` | Passed; equivalent build with cached layers |
| `docker buildx build --load --platform linux/amd64 --target dev-base --tag dev-base:0.1.0-dev-amd64 --progress plain .` | Passed under emulation |
| README offline smoke command, using `bash /checks/base.sh` | Passed on arm64 and emulated amd64 |
| Same test with `--tmpfs /local:rw,uid=1000,gid=1000,mode=0700` | Passed on arm64 with initially empty home |
| Same test with `--cap-drop ALL --security-opt no-new-privileges` | Passed on arm64 |
| `docker run --rm -t --network none dev-base:0.1.0-dev zsh -ic` with theme, prompt, fzf widget and `compaudit` assertions | Passed; no shell warnings |
| Two recreated containers sharing a temporary bind-mounted `/work` | File persisted; installed eza remained available |
| Restricted build with missing repository secret, then with missing artifact mirror | Both failed with the intended error before installation; no fallback attempted |
| `bash -n modules/base.sh tests/base.sh`, `git diff --check`, Dev Container JSON parsing and local Markdown link checks | Passed |

The first build exposed the upstream `coreutils-single` conflict; the installer
now explicitly swaps it for `coreutils`. Strict shell checks exposed writable
archive directories and fzf initialization without a TTY; permissions and the
TTY guard were corrected, then both architectures passed the final tests.

Remaining validation boundaries: actual VS Code attach/UID remapping, approved
internal mirrors/CA/proxy and a fully prepositioned air-gapped build are untested.
Release SBOM/scanning and multi-platform publishing belong to milestone 5; no
image release or publishing has been performed. The original implementation is
committed as `4e37f86`, contained in the local `origin/main` tracking ref.

### Review corrections, 2026-12-13

Fixed the five reviewed defects: suppressed the first-user Zsh wizard globally,
requested Docker init explicitly in the Dev Container example, moved metadata
arguments after installation, separated tool versions from banners/RPM names,
and included versions in eza/tini mirror filenames. Upstream URLs and checksums
are unchanged. README now explains Dev Container workspace/init behavior and
source-revision arguments.

`tests/base.sh` now compares inventory versions with installed RPMs/binaries and
starts a real `zsh -i` in a 120x40 pseudo-terminal with an empty temporary home.
The earlier empty-home test had no TTY; the earlier TTY test used the image home.
Neither checked the first-user wizard case.

| Executed command or check | Result |
|---|---|
| `docker buildx bake dev-base --load --progress plain` | Passed; rebuilt native arm64 installation and loaded `dev-base:0.1.0-dev` |
| `docker buildx build --target dev-base --platform linux/amd64 --tag dev-base:0.1.0-dev-amd64 --load --progress plain .` | Passed under emulation |
| README offline smoke command with expanded `tests/base.sh`; `--platform linux/amd64` and amd64 tag for the emulated run | Passed on arm64 and emulated amd64, including TTY startup, `ys`, fzf widget, `compaudit` and inventory version checks |
| Same test with empty `/local`, `--cap-drop ALL` and `--security-opt no-new-privileges`; `/proc/1/comm` assertion | Passed on arm64; PID 1 is image tini |
| `docker buildx bake dev-base --load --set dev-base.args.IMAGE_VERSION=0.1.0-cache-check --set dev-base.args.SOURCE_REVISION=cache-check --set dev-base.tags=dev-base:cache-check --progress plain` | Passed; all installation layers cached; image inspection confirmed changed labels and identical filesystem layers |
| Installed Dev Containers CLI `up` against a temporary copy of the example, adding only `--rm` and `--network=none` run arguments | Passed with CLI 0.92.0 / Node 24.22.3 from VS Code; `Init=true`, PID 1 `docker-init`, user `dev`, workspace `/workspaces/workspace`, `ys` loaded. Test container stopped and automatically removed |
| `bash -n modules/base.sh tests/base.sh`, Python syntax/Dev Container JSON parsing, local Markdown link checks and `git diff --check` | Passed |

The CLI test does not establish a VS Code GUI attach or Linux UID remapping.
Actual restricted mirrors/CA/proxy and a prepositioned air-gapped build remain
unverified. Review corrections are recorded in commit `452ba71`.

### Python/native-wheel milestone, 2026-12-13

Implemented four variants using shared native installation and one parameterized
CPython/Boost.Python build. Runtime remains non-root with the established home,
workspace, shell and init. Image versions now omit the redundant `dev` suffix.
Final-stage inventory/labels do not invalidate the shared installation cache.

Validation exposed and corrected: the build argument must be `PYTHON_VARIANT`
because CPython reserves `PYTHON_GIL`; CPython 3.15 needs system libmpdec for
`_decimal`; cp315t/arm64 psutil requires a source build with locked backends;
an external symlink does not preserve venv discovery, so `python-tools` is a
small executable wrapper. Boost.Container 1.93 is now header-only upstream;
the fixture exercises PMR allocation instead of expecting an obsolete `.so`.
The Boost.Python no-GIL declaration requires its `HAS_CXX11` compile definition.

| Executed command or check | Result |
|---|---|
| `docker buildx bake dev-base --load --progress plain` | Passed; native arm64 `dev-base:0.1.0` |
| Base offline test with empty home, dropped capabilities and no-new-privileges | Passed on arm64 after the shared-source/inventory refactor |
| `docker buildx build --platform linux/amd64 --target dev-base --tag dev-base:0.1.0-amd64 --load --progress plain .` and base offline smoke | Passed under emulation |
| `docker buildx bake dev-python315-nogil --load --progress plain` and `docker buildx bake dev-python314 dev-python314-nogil dev-python315 --load --progress plain` | Passed on native arm64; final builds reused CPython/Boost layers after wrapper/pip/inventory corrections |
| `docker run --rm --network none --mount type=bind,source="$PWD/tests",target=/checks,readonly dev-python:<variant>-0.1.0 bash /checks/python.sh` for `3.14`, `3.14-nogil`, `3.15`, `3.15-nogil` | All four passed on native arm64: base smoke/TTY, inventory versions, Python stdlib, shared libraries, Boost.Python+Container PMR wheel build/audit/import, concurrent C++ calls, correct GIL state, clean venv isolation, Ruff/mypy/ty/pytest/IPython and Thrift C++/Python Compact round trips |
| Bake `python --load` with `--set '*.platform=linux/amd64'` and four explicit `<target>.tags=dev-python:<variant>-0.1.0-amd64` overrides | All four connected builds passed under emulation; separate local tags preserve the arm64 images |
| Same full offline Python smoke with `--platform linux/amd64` and the four `-amd64` tags | All four passed under emulation, including the matching Python ABIs, libquadmath and concurrent no-GIL C++ calls |
| Bake build of `dev-python315-nogil` with changed `IMAGE_VERSION`/`SOURCE_REVISION` and `output=type=cacheonly` | Passed; every installation/inventory layer remained cached |
| Shell/Python syntax, Dev Container JSON, local Markdown links and `git diff HEAD --check` | Passed; owner-controlled requirements unchanged |

The fixture wheels require the image's Python/Boost libraries; auditwheel reports
`manylinux_2_39` compatibility floors for both architectures. This is not
validation of an arbitrary downstream wheel or of an older glibc deployment.
Actual restricted indexes/mirrors, offline image builds and Python-image VS Code
GUI integration remain unverified. The implementation was subsequently recorded
in commit `520a063`.

### Python review follow-up, 2026-12-13

The previous smoke checked explicit venv imports but missed PATH fallback into
the image's Python-tools interpreter. It also did not exercise custom-CA trust
with uv/Requests. Those earlier results do not establish project-runner isolation
or an end-to-end corporate build.

Changes: remove the tools venv from PATH, retain only environment-independent
CLI links, and record explicit paths for other supplied tools. The project
fixture declares a pytest test group, resolves it from hash-checked local wheels
and runs it in its own venv without PYTHONPATH. Missing `ldd` dependencies now
cause an explicit failure. `tests/run.sh` owns the five-pair/two-platform matrix
and its exit status; per-image logs are generated under `dist/test-results/`.

uv and Requests use system CA trust. A loopback HTTPS fixture checks untrusted
CA rejection, trusted CA acceptance for curl/CPython ssl/pip/uv/Requests, and
hostname rejection, with clients running as the normal image user. This changes
only a disposable test container's trust store. Thrift uses the Apache archive.

External release/revision/SHA256 inputs moved unchanged into four plain data
files in `modules/versions/`, one per installer/cache boundary. Bake chooses a
Python series; its exact patch version is declared only in `python.env`. Cached
Boost/Thrift source archives have stable internal names, removing repeated
version strings from downstream scripts. uv has one standalone pin, rather than
a second copy in the Python package environment. Base/frontend digests remain
in the Dockerfile; the generated Python package lock remains the package source
of truth. No configuration parser or alternate build system was added.

Generic pip/pip3 also dispatch through the current Python: an unseeded project
venv fails explicitly rather than invoking the image's pip. `TAG_SUFFIX` gives
the five non-native validation builds separate local tags with one Bake command.

| Executed check | Result |
|---|---|
| Pin migration compared with the old installer values | All release/revision/SHA256 values unchanged; uv removed only from the duplicate Python package installation |
| New project PATH regression on the previous Python 3.15 no-GIL image | Failed at the expected image pytest fallback |
| `docker buildx bake dev-base python --load --progress plain` | Passed; all five native arm64 targets rebuilt, then the final tools-only correction reused the C++/CPython cache |
| `TAG_SUFFIX=-amd64 docker buildx bake dev-base python --load --set '*.platform=linux/amd64' --progress plain` | Passed; all five amd64 targets rebuilt under emulation |
| `bash tests/run.sh 0.1.0 arm64` | 5 passed, 0 failed, including project pytest installation/execution, pip dispatch and four loopback CA checks |
| `bash tests/run.sh 0.1.0` | 10 passed, 0 failed, exit 0: five native arm64 and five emulated amd64 images; all eight Python cases passed the project, native-wheel, Thrift and loopback CA checks |
| Injected `ldd` output containing valid Python/Boost entries and an additional missing library | Python smoke exited 1 at the missing-library guard |
| `bash tests/run.sh missing-review-image arm64` | 0 passed, 5 failed, exit 1; no image pulls |
| Source syntax, JSON, local Markdown links and diff whitespace | Passed |

Build, matrix and negative-control logs were saved locally under
`dist/test-results/2026-12-13-python-review/` (ignored by Git).

There is no native amd64 builder in the current Docker setup; its results are
emulated. Availability of AlmaLinux 10/CRB/EPEL, external artifacts and Python
packages for all ABI/architecture combinations on approved Artifactory mirrors
remains unverified. No corporate system was accessed or fully restricted build
run. The local CA fixture
establishes client trust behavior, not corporate mirror completeness. No commit,
push or image publishing was run for this follow-up.

### Boost 1.90 compatibility image, 2026-12-15

The owner selected a separate CPython 3.14 GIL target for prebuilt extensions
requiring Boost 1.90.0; the four default targets keep Boost 1.93.0. The explicit
`dev-python314-boost190` target reuses the existing installers with a second
checksum-pinned Boost release. Boost 1.90 does not expose the module no-GIL API
used by the default fixtures, so this target is GIL-only.

System XML/LAPACK and the other system libraries from the supplied `ldd` output
already loaded in the previous amd64 image. The new smoke test loads exact
versioned Boost SONAMEs, including Container and the interpreter-specific Python
library. Its wheel exercises Program Options and Container PMR, is imported in
a clean project venv, and must have no unresolved `ldd` dependencies.

| Executed command or check | Result |
|---|---|
| `docker buildx bake dev-python314-boost190 --print` and `docker buildx bake python --print` | Passed; new target selects Boost 1.90.0 / Python 3.14 GIL; default targets and tags unchanged |
| `docker buildx bake dev-python314-boost190 --load --progress plain` | Passed on native arm64; `dev-python:3.14-boost1.90-0.1.0` |
| Offline `tests/python.sh` on the new arm64 image | Passed; all nine Boost 1.90 SONAMEs from the supplied output plus system libraries, native wheel build/audit/import/calls, GIL state, project isolation, Python tools and Thrift round trips |
| Offline `tests/corporate-ca.py` on the new arm64 image | Passed; normal-user curl/ssl/pip/uv/Requests trust and hostname checks |
| Updated offline Python smoke on existing arm64 `dev-python:3.14-0.1.0` and `dev-python:3.15-nogil-0.1.0` | Both passed with Boost 1.93.0 |
| `docker buildx bake dev-python314-boost190 --load --set '*.platform=linux/amd64' --set dev-python314-boost190.tags=dev-python:3.14-boost1.90-0.1.0-amd64 --progress plain` | Passed under emulation; separate amd64 image loaded |
| Offline `tests/python.sh` and `tests/corporate-ca.py` on the new amd64 image | Both passed under emulation, including all required SONAMEs, wheel import/Program Options/Container PMR, clean venv, Thrift and CA checks |
| Runtime inventories on both new images | Confirmed Boost 1.90.0, CPython 3.14.11 GIL, expected architectures and all nine required Boost library filenames |
| `docker image save dev-python:3.14-boost1.90-0.1.0-amd64` piped to `gzip`, then archive metadata/SHA256 verification | Passed; `dist/boost190/dev-python-3.14-boost1.90-0.1.0-linux-amd64.tar.gz`, 1,127,796,100 bytes (1.05 GiB), correct tag, linux/amd64 and non-root user; checksum in adjacent `SHA256SUMS` |
| Bash/Python fixture syntax, local Markdown links and `git diff --check` | Passed; owner-controlled requirements unchanged |

The actual `pykf.kahvefali` wheel/shared object is not present in this repository;
its import and the downstream project tests have not been run here. Logs are in
`dist/test-results/boost190/`. No corporate system was accessed.
These are local builds from the uncommitted working tree, with source-revision
label `uncommitted`; no commit, push or release publication was performed.

### Common Docker requirement restored, 2026-12-15

The owner explicitly requested recording the lost Docker workflow in the
requirements. FR-10 now requires Docker CLI and Compose in the base and every
derived image; NFR-11 covers opt-in external-daemon access and socket GID
compatibility for the non-root user. AC-13 requires client checks and a real
opt-in sibling-container test, alongside the normal no-socket startup test.

Read-only checks confirmed that `dev-python:3.14-boost1.90-0.1.0-amd64` has no
Docker executable. Both that image and native `dev-base:0.1.0` run as `dev`
UID/GID 1000 and have neither a sudo executable nor an installed sudo RPM.
Current tracked sudo references are documentation only. The historical
`base.dockerfile` before commit `4e37f86` installed sudo and granted
`NOPASSWD:SETENV:ALL`; the removed Docker entrypoint used it for socket GID
alignment. That historical configuration is not present in the current images.

This update changes requirements/design/status only. Docker installation and
daemon integration remain unimplemented and untested in the current images.
Next: restore the shared Docker CLI/Compose installation and the explicit
non-root daemon workflow, then build and validate AC-13 on both platforms.

The owner's downstream diagnostic screenshot also reports a project startup
hook invoking `sudo chmod 666` on the mounted socket. NFR-11/AC-13 now explicitly
require preserving socket permissions and testing actual group-based access
with restrictive permissions; a world-writable socket can mask a missing group
configuration. The downstream project files were not available for inspection.

### 0.2.0 — Docker clients and non-root daemon integration, 2026-12-15

Implemented a shared `modules/docker.sh` installer in final base/Python stages,
before inventory. It preserves the existing Boost/CPython build cache and uses
official AlmaLinux 10 RPMs: Docker CLI 29.10.2, Compose 5.8.1 and Buildx 0.39.1.
Both architectures have fixed SHA256 pins; the pinned Docker signing key and
RPM signatures were verified. The image supplies clients, with no daemon,
sudo, automatic socket mount or host permission changes.

Inventory and base smoke now require the clients and plugin paths/versions.
The opt-in Compose example uses a read-only socket mount and the actual socket
GID from a local `.env`; an unset GID fails configuration. Existing consumers
must replace `sudo chmod 666` hooks with the documented supplementary group.
The integration fixture uses a root-owned `0660` relay socket, GID 29001,
while the client and its sibling container remain non-root. The relay preserves
Docker's full-duplex streams and leaves the real socket owner/mode unchanged.

| Executed command or check | Result |
|---|---|
| `docker buildx bake dev-base --load --progress plain` | Passed; native arm64 `dev-base:0.2.0` |
| Bake `dev-base dev-python314-boost190 --load --set '*.platform=linux/amd64'` with explicit `-amd64` tags | Passed under emulation; requested `dev-python:3.14-boost1.90-0.2.0-amd64`; expensive native/Python layers cached |
| `docker buildx bake dev-python314-boost190 --load --progress plain` | Passed; native arm64 compatibility image |
| Offline `tests/base.sh` on both new base images | Passed; CLI/plugins/inventory, non-root writable runtime, clean interactive shell and no default socket |
| Offline `tests/python.sh` and `tests/corporate-ca.py` on both compatibility images | Passed; Python 3.14.11 GIL, exact Boost 1.90 SONAMEs and native wheel import, project isolation, Thrift and CA workflows |
| `bash tests/docker.sh IMAGE` on all four new base/compatibility images | Passed; access denied without the socket group, then `docker exec --user dev`, info/ps, Compose config, preloaded sibling execution and an offline Buildx build; upstream socket unchanged |
| `DOCKER_API_VERSION=1.52 bash tests/docker.sh dev-python:3.14-boost1.90-0.2.0-amd64` | Passed against local Engine 29.10.1 using the API ceiling of Docker 29.1; this is not a test on the actual corporate Engine 29.1.3 |
| Actual Compose `up --pull never --no-build --abort-on-container-exit --exit-code-from smoke`, then `down`, from the amd64 compatibility image with `DOCKER_API_VERSION=1.52` | Passed; preloaded service ran as non-root, exited 0 and was removed |
| Opt-in Compose config with missing GID, then with `DOCKER_SOCKET_GID=29001` | Correctly rejected missing GID; explicit GID parsed with the intended non-root image and read-only socket mount |
| Bash/Python syntax, example JSON, local Markdown links and `git diff --check` | Passed |
| Docker save/gzip, archive metadata verification, `docker image load --input ...tar.gz` and SHA256 checks | Passed; correct 0.2.0 tag, linux/amd64 and user `dev`; archive 1,189,064,521 bytes (1.11 GiB) |
| Docker Scout 1.28.0 SBOM from the local uncompressed archive | Passed without registry lookup; SPDX 2.3 report supplemented with the separately compiled Boost 1.90.0 and its verified source checksum, which the RPM catalog did not discover |
| Docker Scout CVE scan from the SPDX report | Blocked: Scout requires Docker ID login; no CVE report or vulnerability pass is claimed |

Artifacts are in `dist/0.2.0/`: the amd64 tar.gz, component inventory, SPDX SBOM
and `SHA256SUMS`. Logs are in `dist/test-results/0.2.0-docker/`.
Broader Boost 1.93 family bakes were interrupted (exit 130) when they required
unrelated toolchain rebuilds. The four default Python variants are not declared
validated at 0.2.0; this milestone covers the base and requested compatibility
target on both platforms. The source-revision label remains `uncommitted`.
No commit, push, publication or corporate-system access was performed.

Next validation is the consuming project's actual WSL workflow using the new
tag and socket group configuration; its source/configuration is not available
in this checkout.
