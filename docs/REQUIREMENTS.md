# Development Images — Software Architecture & Functional Requirements

Status: initial requirements for technical specification and implementation.

## 1. Purpose

Create and maintain a family of reusable, versioned OCI development images for engineers and AI coding agents. The images shall provide predictable, disposable working environments on Linux, Windows/WSL and macOS/Apple Silicon. They are development infrastructure, not application production images.

The project shall support individual technology-specific images and a broad general-purpose `dev-all` image. The latter deliberately optimizes for unforeseen engineering tasks, tool discoverability and offline readiness rather than minimum image size. It must not accidentally become the dependency contract of any application developed inside it.

## 2. Scope and product architecture

- **FR-01 — System base.** Use an official AlmaLinux 10 standard/base image as the initial default, rather than Toolbox, Alpine or a micro image. Keep the upstream reference configurable and validate its exact repository/tag and architecture support. Alternative bases or major versions are not required in the first implementation.
- **FR-02 — Common base.** `dev-base` shall supply the common system utilities, user setup, shell configuration, certificates and environment conventions. Every other image shall inherit these common capabilities.
- **FR-03 — Specialized images.** Provide the image family specified below. A project can consume an image directly or extend it with project-specific dependencies.
- **FR-04 — Composability.** Installation and configuration of a capability shall have a single maintained implementation shared by specialized images and `dev-all`. Do not simulate multiple inheritance by indiscriminately copying entire filesystems from other images. Reusable installation modules or equivalent well-structured multi-stage targets are acceptable. Installation order and dependencies shall be explicit.
- **FR-05 — General-purpose image.** `dev-all` shall provide the union of approved specialized capabilities, plus the general-purpose data, document, media and engineering tools below. It shall support common tasks without downloading additional dependencies at runtime. Additional heavy ecosystems are out of scope unless explicitly enabled.
- **FR-06 — Versioning.** Images shall have stable names and explicit release tags. A release shall identify the upstream base, component versions, source revision and supported platforms. Floating convenience tags may be offered but are not the reproducible release contract.

| Image | Intended capability |
|---|---|
| `dev-base` | Common Linux, shell, Git, file and network tools |
| `dev-python` | Python and its development tools |
| `dev-node` | Node.js, npm, JavaScript and TypeScript |
| `dev-java` | JDK and Java build tools |
| `dev-cpp` | C/C++ compilers, build systems and diagnostics |
| `dev-rust` | Rust toolchain and Cargo |
| `dev-go` | Go toolchain |
| `dev-data` | Data analysis, classical ML, Jupyter, scientific computing |
| `dev-k8s` | Kubernetes, container and infrastructure clients |
| `dev-all` | All approved capabilities plus general-purpose agent utilities |

## 3. Common environment

- **FR-07 — Shell.** All images shall use Zsh as the default interactive login shell, with Oh My Zsh and the `ys` theme. Bash and POSIX `sh` shall remain available for scripts and builds. Pin Oh My Zsh and external plugin revisions, disable automatic updates and avoid network access from shell startup. Configure completions and plugins only when their tools are installed. Noninteractive commands must not depend on `.zshrc` or emit prompt/banner noise.
- **FR-08 — Shell enhancements.** Include `zsh-autosuggestions`, `zsh-syntax-highlighting` (loaded last among relevant interactive plugins), `fzf`, `bat`, `eza`, `zoxide` and `tmux`. Provide practical integrations for Git, Docker, Kubernetes and language tools where available; avoid overriding standard command behavior in scripts. Check that the `ys` prompt renders correctly in a normal VS Code terminal.
- **FR-09 — User and permissions.** Default to an unprivileged development user with a writable home and workspace. UID/GID shall be configurable or remappable by Dev Containers, with collision handling and working ownership of relevant caches. System installation occurs at build time as root. Any sudo access must be explicit and documented, not an agent prerequisite.
- **FR-10 — Common CLI.** Provide common GNU utilities, Git and Git LFS, SSH clients, curl/wget, CA trust, OpenSSL, editors, file/archive tools, text search, basic networking and diagnostics, Docker CLI and the Docker Compose plugin. Docker CLI and Compose are common capabilities of `dev-base` and every derived image, including every Python variant. See Appendix A for the initial inventory.
- **FR-11 — Configuration.** Use consistent locale, PATH, working directory and environment conventions. Avoid globally injecting project-specific language settings, credentials or proxy secrets. Interactive shell configuration shall not be necessary for language tools to work in noninteractive execution.

## 4. Language and task capabilities

- **FR-12 — Toolchains.** Each language image shall include the corresponding compiler/interpreter, package/build tools and common development support in Appendix A. The `dev-all` image shall also offer Perl, Lua and Ruby for ad hoc tasks. Exact versions must be chosen and documented during technical specification; use supported releases and allow relevant versions (e.g. Java 17) to be configured. Node.js shall use a supported LTS release and supply npm, npx, pnpm and TypeScript without runtime downloads for basic usage.
- **FR-13 — Structured data.** `dev-all` shall support JSON, YAML, XML, XPath, XSLT, CSV/TSV and common binary/text conversions directly, through CLIs and Python libraries. XML processing must not require implementing a custom parser or downloading packages.
- **FR-14 — Documents and multimedia.** `dev-all` shall support image conversion, SVG rendering, PDF extraction/rendering/manipulation, OCR, office document processing/conversion, diagram generation and audio/video conversion. Include fonts and headless runtime dependencies required by validated workflows. Keep protective parser policies and resource limits; do not globally relax them just to make a test pass.
- **FR-15 — Data environment.** `dev-data` and `dev-all` shall provide locked scientific/data analysis tooling, classical ML and JupyterLab. Keep project dependencies isolated from the supplied toolbox environment. Deep-learning GPU stacks, CUDA, Spark and Hadoop are excluded from the initial default inventory.
- **FR-16 — Infrastructure tools.** `dev-k8s` and `dev-all` shall contain approved Kubernetes, container and cloud clients beyond the common Docker CLI/Compose baseline in FR-10. Database/storage clients are supplied in `dev-all`; database servers, a Docker daemon and systemd are not required. Client availability shall not imply credentials, socket access or elevated runtime permissions.
- **FR-17 — Inventory resolution.** Appendix A lists desired tools, not verified AlmaLinux RPM names or proof of package availability. Codex shall resolve actual package names, compatible versions, upstream sources, checksums and architecture support. Any missing required capability, substitution or licensing obstacle shall be documented and brought to the owner for decision; do not silently omit tools or claim success from package names alone.

## 5. AI-agent-specific behavior

- **FR-18 — Discovery.** Every image shall expose `/etc/dev-environment/capabilities.md`, `tools.json` and `versions.json`, generated or validated against installed capabilities. The Markdown shall group tools by task and give concise command examples; JSON shall provide machine-readable names, commands, versions and relevant invocation paths. No credentials or host-specific sensitive paths shall appear there.
- **FR-19 — Toolbox isolation.** Install general-purpose Python libraries in a separate environment such as `/opt/toolbox/venv` with an explicit executable such as `toolbox-python`. Do not put its site-packages on global `PYTHONPATH` or silently make it the project's interpreter. Projects shall use their own environments and manifests; global npm executables and system development libraries must not substitute for declared project dependencies.
- **FR-20 — Clean verification.** A project must be able to test/build using only its declared dependencies in an independently defined clean environment. Document this workflow and demonstrate that the toolbox Python libraries are not implicitly inherited by a fresh project venv. The image tests are not a substitute for downstream application tests.
- **FR-21 — Agent guidance.** Supply a short reusable snippet for downstream project `AGENTS.md` pointing to the capability inventory. Encourage existing reliable tools for temporary tasks, declared dependencies for shipped code, and no unnecessary installs. The image does not itself install or require a specific AI agent; Codex is a consumer, not a hard runtime dependency.

## 6. Build, distribution and reproducibility

- **NFR-01 — Build interface.** Use Docker/BuildKit and a declarative `docker-bake.hcl` or equivalent agreed Buildx interface. A developer shall be able to build one image, `dev-all`, or the family, with common dependencies built automatically. Local builds load the native image; publishing is explicit and separate. The technical design shall avoid reliance on a base image being manually pushed or preloaded.
- **NFR-02 — Platforms.** Target `linux/amd64` and `linux/arm64`. Prefer native builds when practical. Validate platform-specific binaries and package availability; isolate architecture-sensitive caches. Report untested architectures as untested, not passed. Document any approved exception (especially proprietary tools).
- **NFR-03 — Reproducibility.** Pin release base digests, direct/transitive dependencies where possible, package sources and external tool releases/checksums. For RPM dependencies use controlled repository snapshots or an equivalent archived, identified package set where available. State the precise reproducibility guarantees and remaining mutable inputs. Bit-for-bit reproducibility is not a first-release requirement; equivalent declared components and repeatable validation are.
- **NFR-04 — Dependency supply chain.** Support ordinary connected builds and restricted corporate builds using internal container registries, RPM mirrors, wheelhouses/indexes, npm/Maven/Gradle/Cargo/Go mirrors, Git artifacts and other approved binary sources. Make source locations configurable, without committing company credentials or host-specific configuration. A restricted build must not silently fall back to public repositories. A truly air-gapped build requires prepositioned base images, BuildKit frontend and dependency artifacts; document prerequisites and fail clearly when missing.
- **NFR-05 — CA and proxy.** Support optional corporate CA bundles and proxy configuration. Account for host/builder trust and language-specific trust stores as applicable. Preserve TLS verification. Build secrets and SSH mounts shall be used where credentials are needed; do not embed secrets in ARG, ENV, copied files, layers or logs.
- **NFR-06 — Cache efficiency.** Put stable steps before frequently modified inputs; reuse BuildKit caches; scope caches by architecture and relevant version. Clean package-manager temporary data in the layer that creates it. A clean build must not rely on previous caches. Use narrow build contexts and `.dockerignore`. Do not optimize size at the expense of required capabilities.
- **NFR-07 — Security.** Default runtime shall be non-root and non-privileged. Do not mount Docker socket, SSH keys, cloud/Kubernetes credentials or the host home by default. No exposed Docker TCP daemon. No blanket seccomp/capability relaxation; document opt-in debugging requirements. Use trusted sources, verification, vulnerability scanning and SBOM generation; record findings and approved exceptions. Signing/provenance support may be added to release workflow without requiring keys for local builds.
- **NFR-08 — Maintenance.** Version and update the images as a product. Provide deliberate dependency update procedure, changelog, OCI labels, build/test instructions, and an explicit publish operation. Do not auto-update tools at shell startup or container creation.
- **NFR-09 — Workspace and data.** Running containers shall be disposable. Source code, datasets, outputs and persistent service state live in bind mounts/volumes outside the container writable layer. Keep reusable installed toolbox environments outside the workspace mount point. Document ownership, architecture-specific caches and WSL filesystem performance.
- **NFR-10 — VS Code.** Supply minimal Dev Container examples with `remoteUser`, compatible UID/GID mapping, init/reaping as appropriate, and Zsh terminal configuration. Make first start independent of public downloads for image tools; separately document VS Code Server, VSIX and feature artifact provisioning in restricted environments. Test noninteractive startup as well as interactive shell.
- **NFR-11 — Docker from development containers.** Support Docker CLI and Compose against an explicitly configured external Docker daemon from the default non-root development user. For an explicitly mounted host Unix socket, support differing host socket GIDs without assuming a fixed Docker group GID. Supply an opt-in Dev Container example with working socket permissions. Preserve host socket ownership and permissions; world-writable socket workarounds such as `chmod 666` are unacceptable. Preserve normal startup without a daemon or socket. Endpoint access and mounts remain opt-in under NFR-07; sudo access remains governed by FR-09.

## 7. Acceptance criteria

At each milestone, build actual images and run relevant tests where the environment permits. Record commands, platform, result and limitations. Static review is not evidence of a successful build.

| ID | Acceptance criterion |
|---|---|
| AC-01 | A clean native build of `dev-base` completes and produces a loadable image; default user is non-root and can write to its home/workspace. |
| AC-02 | Interactive Zsh loads Oh My Zsh, `ys`, approved plugins and enhancements with no missing-tool errors or public network requirement; noninteractive Bash/Zsh execution succeeds. |
| AC-03 | Every specialized image runs a meaningful minimal workflow: Python venv/test, Node/TypeScript, Java compilation, C/C++ build, Rust build, Go build, tabular analysis and client checks as applicable. Test fixtures use prepositioned dependencies. |
| AC-04 | `dev-all` passes the specialized capability tests plus XML parsing/validation, XPath/XSLT, JSON/YAML/CSV processing, PDF text/rendering, image conversion, headless office conversion, OCR and diagram rendering using small local fixtures. |
| AC-05 | Runtime smoke tests of supported offline workflows pass with `--network none`; distinguish offline runtime from an offline build. |
| AC-06 | Capability inventories agree with installed tools, versions and commands; required executable absence fails relevant tests. |
| AC-07 | A fresh project Python venv cannot import toolbox-only libraries by default, while `toolbox-python` can. |
| AC-08 | Container recreation preserves a mounted workspace; a mounted workspace does not hide installed toolbox utilities. |
| AC-09 | Local native builds and documented multi-platform release workflow behave as stated; verify both architectures when builders are available. |
| AC-10 | Restricted source configuration has no public fallback; verified restricted build if dependencies are supplied, otherwise explicit unverified status and missing artifacts. |
| AC-11 | No embedded credentials or default privileged access; vulnerability scan and SBOM are produced for release candidates, or precise tool/environment blockers are recorded. |
| AC-12 | README documents build, run, extend, Dev Container integration, versions, tool inventory, mirrors/CA and update workflow. |
| AC-13 | `dev-base` and every provided specialized image pass Docker CLI and Compose availability checks. A separate opt-in integration test, running as the default non-root user against an external daemon, passes `docker info`, `docker ps`, `docker compose config` and launching/removing a sibling container. Use preloaded fixture images with pulling and container networking disabled. Exercise group-based access with a socket owned by another UID, a GID different from the user's primary GID and restrictive owner/group permissions such as `0660`; a world-writable socket does not establish a passing permissions test. The normal no-socket startup test must also pass. |

## 8. Initial implementation sequence (proposed)

1. Read-only discovery and technical specification: inspect host architecture, Docker/Buildx availability, repository state and constraints. Resolve upstream image, package inventory, versions and build graph. Record open decisions. Do not implement until this plan is reviewed.
2. `dev-base`: build interface, non-root user, Zsh/Oh My Zsh/ys and enhancements, common tools, tests, inventory and VS Code sample.
3. Language modules and specialized images, incrementally validated.
4. Data, document, multimedia and infrastructure modules, then `dev-all` and offline tests.
5. Multi-platform/restricted-source support, release metadata, SBOM, scanning and documentation. Design these concerns from the outset rather than retrofit them at the end.

## 9. Open technical decisions

- Exact AlmaLinux 10 upstream reference/digest, release naming and version policy for each language/toolchain. Java 17 support is desirable; no other exact language release is mandated yet.
- Initial registry namespace, CI provider, actual internal mirror URLs, CA inputs and available builders. Do not invent these.
- Preferred source and verified platform coverage for tools unavailable in official RPM repositories; permitted licensing and binary redistribution policy.
- Which tools in the desired inventory merit alternatives or explicit exclusions (e.g. overlapping XML/CSV tools, heavyweight document components and proprietary clients). Preserve task capabilities and obtain approval for omissions.
- Exact structure of installation modules and whether to use one multi-stage Dockerfile or separate image Dockerfiles with Bake target contexts.

## Appendix A — Initial desired tool inventory

Items are executable/tool/project names, not necessarily package names. Verify variants (e.g. `yq` implementations), dependencies and architectures. Include supporting libraries/fonts as necessary. Alternatives are not permission to drop required capabilities; identify omissions during review.

| Capability | Initial inventory |
|---|---|
| Common shell | zsh, bash, sh, Oh My Zsh (ys), autosuggestions, syntax-highlighting, fzf, bat, eza, zoxide, tmux, bash-completion |
| System/text/files | coreutils, findutils, grep, sed, gawk, rg, fd, diff, patch, dos2unix, iconv, xxd, file, which, tree, less, man-db, vim, nano, rsync, procps-ng, psmisc, lsof, ncdu, inotify-tools |
| Archives | tar, gzip, bzip2, xz, zstd, zip, unzip, 7z |
| Common network | Git, Git LFS, OpenSSH clients, curl, wget, openssl, CA certificates, iproute, iputils, dig/nslookup/host, nc |
| Common container clients | Docker CLI, Docker Compose plugin |
| Python | Python, pip, uv, uvx, venv, development headers, Ruff, mypy, pytest, IPython |
| Node | Node.js LTS, npm, npx, pnpm, TypeScript, Prettier |
| Java | JDK, Maven, Gradle |
| C/C++ | GCC/G++, Clang/Clang++, make, CMake, Ninja, Meson, autoconf, automake, libtool, pkg-config, ccache, GDB, LLDB, clang-tidy, clang-format, cppcheck, Valgrind, binutils (objdump/readelf/nm/strings), ldd, strace, ltrace |
| Rust | rustc, Cargo, rustfmt, Clippy, rust-analyzer |
| Go | go, gofmt |
| Additional languages | Perl, Lua, Ruby/gem |
| General development | ShellCheck, shfmt, hyperfine |
| Structured data | jq, yq, xmllint, xmlstarlet, xsltproc, xq (verify chosen implementation), csvkit, qsv, Miller |
| Documents/PDF | Pandoc, Poppler CLI (pdftotext/pdfinfo/pdftoppm), Ghostscript, qpdf, LibreOffice headless, Tesseract with English data |
| Images/media | ImageMagick, GraphicsMagick, FFmpeg, ExifTool, Inkscape CLI, libvips |
| Diagrams | Graphviz, PlantUML, Mermaid CLI (local headless browser/runtime if needed) |
| Databases/storage | sqlite3, DuckDB CLI, psql, mongosh, redis-cli, MariaDB/MySQL client, rclone, MinIO client |
| Advanced networking | HTTPie, traceroute, mtr, socat, tcpdump, nmap, iperf3, grpcurl, protoc |
| Infrastructure | kubectl, Helm, k9s, kubelogin, Kustomize, Buildx, Azure CLI, AWS CLI, Terraform, OpenTofu |

### Python toolbox / data environment library inventory

- Data: numpy, pandas, polars, pyarrow, duckdb.
- Scientific and ML: scipy, sympy, statsmodels, scikit-learn, xgboost, lightgbm.
- XML/HTML and serialization: lxml, xmltodict, beautifulsoup4, defusedxml, pyyaml, orjson, msgpack, tomlkit.
- Office/PDF: openpyxl, xlsxwriter, python-calamine, pypdf, pymupdf, pdfplumber, reportlab, python-docx, python-pptx.
- Images: pillow, opencv-python-headless, scikit-image.
- Visualization: matplotlib, seaborn, plotly, altair, bokeh.
- Networking/databases: requests, httpx, aiohttp, websockets, sqlalchemy, pymongo, psycopg, redis.
- Graphs/validation: networkx, graphviz, pydantic, jsonschema.
- CLI and tests: click, typer, rich, textual, pytest, hypothesis, coverage.
- System/development: psutil, watchdog, cryptography, ruff, mypy, ipython.
- Notebooks: jupyterlab, ipykernel, ipywidgets.

## References for implementation

- Docker best practices: https://docs.docker.com/build/building/best-practices/
- Docker Buildx Bake: https://docs.docker.com/build/bake/
- Bake target dependencies: https://docs.docker.com/build/bake/contexts/
- Docker build secrets: https://docs.docker.com/build/building/secrets/
- Development Containers: https://containers.dev/
- AlmaLinux container images: https://github.com/AlmaLinux/container-images
- Oh My Zsh: https://github.com/ohmyzsh/ohmyzsh
