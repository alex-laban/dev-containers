# Environment

Read `/etc/dev-environment/capabilities.md` before installing tools. Installed
commands, executable paths and versions are recorded beside it in `tools.json`
and `versions.json`.

Use existing tools for temporary engineering tasks. Declare dependencies used by
shipped code in the project manifest and lock file. Keep project environments
separate from image tools, and validate the project in its documented clean
environment. Image smoke tests do not replace project tests.
