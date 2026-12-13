# Implementation plan

Status: authorized on 2026-12-13; the local connected base milestone is complete.
Specialized images and the full product release are not implemented yet.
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
examples. Historical repository files and image archives removed; the working
tree contains 16 source/documentation files. Existing Docker images were kept.

## 3. Language images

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
release, publish, push or commit has been performed.
