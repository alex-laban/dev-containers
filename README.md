# Development images

Reusable development environments for engineers and coding agents, built on
AlmaLinux 10. Containers run as `dev`, use Zsh with Oh My Zsh and the `ys` theme,
and keep installed tools outside mounted project directories.

The repository is being rebuilt in validated milestones. `dev-base` is the first
implemented target. The full family and acceptance criteria are defined in
[requirements](docs/REQUIREMENTS.md); current progress is in the
[implementation plan](docs/IMPLEMENTATION-PLAN.md).

## Build an image

From the repository root, with Docker Engine and Buildx:

```sh
docker buildx bake dev-base --load
```

This builds the `dev-base` stage in `Dockerfile` for your machine's native Linux
architecture and loads `dev-base:0.1.0-dev` into your local Docker image store.
It does not publish anything. The same build without Bake is:

```sh
docker buildx build --target dev-base --tag dev-base:0.1.0-dev --load .
```

`--target` selects a named Dockerfile stage. `--tag` names the resulting image.
`--load` makes it available to `docker run`. The final `.` is the build context;
`.dockerignore` admits only the Dockerfile and installation modules.

To build amd64 on an arm64 machine, select the platform explicitly and use a
separate local tag:

```sh
docker buildx build --target dev-base --platform linux/amd64 \
  --tag dev-base:0.1.0-dev-amd64 --load .
```

That build may use emulation. A successful emulated test does not establish
compatibility with every amd64 CPU. The base image and Dockerfile frontend are
pinned by digest; tool versions belong beside their installation code.

Release metadata can be supplied without rerunning installation layers:

```sh
SOURCE_REVISION="$(git rev-parse HEAD)" docker buildx bake dev-base --load
```

With direct Buildx, pass `--build-arg SOURCE_REVISION="$(git rev-parse HEAD)"`
and `--build-arg IMAGE_VERSION=0.1.0-dev`. The revision identifies the committed
source; local uncommitted edits are not represented by that SHA. The default
revision label is `uncommitted`.

## Understand and change the build

1. `Dockerfile` shows the stages, their parents and the commands they run.
2. `modules/base.sh` installs common RPMs, verified shell components and the user.
3. `modules/shell.zsh` configures interactive terminals. Script commands use PATH
   directly and do not depend on this file.
4. `modules/inventory.py` checks required commands and records installed tools
   and versions in `/etc/dev-environment/`.
5. `docker-bake.hcl` supplies convenient target names and local image tags.

To change a tool, edit the installation that owns it, update its verified source
and checksum when applicable, rebuild, then run its smoke test. To add an image,
add a named Dockerfile stage and a Bake target. Reuse a capability's script
instead of copying its installation commands.

Change interactive preferences through runtime settings or your `.zshrc`; for
example, `docker run --rm -it -e EDITOR=nano dev-base:0.1.0-dev` needs no second
base image.

The [technical specification](docs/TECHNICAL-SPEC.md) explains the image graph,
toolbox isolation and compatibility decisions.

## Run and test

```sh
docker run --rm -it \
  --mount type=bind,source="$PWD",target=/work \
  dev-base:0.1.0-dev

docker run --rm --network none \
  --mount type=bind,source="$PWD/tests",target=/checks,readonly \
  dev-base:0.1.0-dev bash /checks/base.sh
```

The default user has no sudo access. No host home, Docker socket or credentials
are mounted automatically. `/work` is the project workspace; `/local` is the
container user's writable home. Tool installations under `/opt` and
`/usr/local/bin` survive mounts over either directory. System-wide interactive
shell configuration also works with an initially empty writable home mount.

On Linux, match bind-mount ownership using Dev Containers UID mapping or build
arguments:

```sh
docker buildx build --target dev-base --tag dev-base:0.1.0-dev --load \
  --build-arg USER_UID="$(id -u)" --build-arg USER_GID="$(id -g)" .
```

`USERNAME` defaults to `dev`. A conflicting username/UID fails clearly; an
existing group with the requested GID is reused. Optional persistent home mounts
should use a directory dedicated to the project, owned by the container user.
The container does not change ownership of host files at startup.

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
docker buildx build --target dev-base --tag dev-base:0.1.0-dev --load \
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

An optional PEM CA bundle can be supplied with
`--secret id=corporate-ca,src=/path/to/ca.pem`. The host and builder may also need
their own trust configuration. Keep credentials out of build arguments and image
layers; authenticated mirror workflows require separate validation.
