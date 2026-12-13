# Repository instructions

This repository builds reusable development images, including a general-purpose AI-agent engineering environment.

## Source of truth

- Read `docs/REQUIREMENTS.md` before proposing or implementing changes.
- The requirements are owner-controlled. Do not silently change, weaken, expand or remove requirements. Surface ambiguities, conflicting requirements, capability substitutions and missing prerequisites for review.
- Keep a lightweight technical specification and implementation plan in `docs/TECHNICAL-SPEC.md` and `docs/IMPLEMENTATION-PLAN.md` once authorized. Avoid redundant documentation. Record significant decisions, actual validation results and blockers.

## Working rules

- Keep the repository understandable to an engineer learning to build these images. Use one readable Dockerfile, plain installation scripts, standard Docker commands and a short explanation of the build flow. Add a helper only when it removes concrete duplication or performs a necessary check.
- Preserve verified mechanisms while replacing their old implementations. The owner authorized removing historical recipes, bundles and drafts from the working tree; do not keep a legacy tree, alternate build system or parallel documentation. Reintroduce capabilities through validated milestones and report what is implemented. Keep specifications and user documentation in English.
- Prefer the simplest maintainable solution. Reuse installation logic across specialized images and `dev-all`; avoid unnecessary frameworks, duplication and deep inheritance.
- Do not assume that an executable name is an AlmaLinux RPM name, that a download is available on every architecture, or that an image tag exists. Verify sources and dependencies. Pin supported versions for releases and distinguish verified facts from proposed choices.
- Preserve non-root runtime, Zsh + Oh My Zsh + `ys`, offline readiness, project/toolbox isolation and least privilege. Never disable TLS verification to fix a build. Do not introduce default credentials, host sockets, broad mounts or privileged runtime flags.
- Keep install scripts noninteractive and fail-fast, with explicit shell semantics. Do not rely on interactive shell initialization for command availability. Ensure user-specific installs and caches have correct permissions.
- Respect approved network access and dependency sources. Do not upload internal files or access corporate systems. Do not publish images, push or commit changes, modify host settings, or perform destructive cleanup without explicit authorization. Inspect existing working-tree changes and preserve them.

## Execution and validation

- Initial assignment is read-only discovery and planning unless explicitly told to implement.
- Once implementation is authorized, work by milestone. Build and smoke-test each affected image; add small deterministic offline fixtures for tool capabilities. Prefer native-platform validation when available. Run relevant checks and fix regressions before declaring a milestone complete.
- If Docker, network access, registry credentials, mirror content or another architecture is unavailable, report the precise limitation and continue with safe independent work. Never represent an unexecuted build/test as passed.
- Report changed files, commands actually run, results, remaining issues and the next proposed milestone. No unnecessary bureaucracy.
