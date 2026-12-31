# AGENTS.md

Bash tool that creates and deletes Apache virtual hosts. Read [CONTEXT.md](CONTEXT.md) for the terms and the reasons behind the design.

## Verify

A change is done when `make check-docker` passes and, if it touches what runs on a real system (packages, Apache, PHP-FPM, database, certificates), `make test-integration` passes on every family:

```bash
make test-integration                        # Debian
make test-integration DISTRO=ubuntu:24.04
make test-integration DISTRO=fedora:42
make test-integration DISTRO=archlinux:latest   # x86_64 hosts only
```

On ARM, `archlinux:latest` does not exist: import the Arch Linux ARM rootfs from archlinuxarm.org with `docker import` and pass it as `DISTRO`.

Run `lamp_virtual_host` and `install.sh` only inside containers or the test sandbox: they change Apache, `/etc/hosts` and installed packages. On the host, `./install.sh --dry-run` is safe.

## Rules

- **The prompts are the interface.** Users answer numbered menus, and tests feed those numbers on stdin. A new, removed or reordered question breaks both: update `tests/`, `tests/integration/run.sh` and the README together.
- **One file.** `lamp_virtual_host` is installed alone by copy or symlink, so all its code stays in it.
- **All families.** Debian, Arch and Fedora differ in paths, services and web user. Put each difference in `detect_platform` or the helpers next to it, and in `install.sh`.
- **Sandboxable paths.** Every system path the scripts read or write goes through `LVH_ROOT`. Paths written inside generated config files stay unprefixed.
- **Stubs.** A new external command that changes the system gets a stub in `tests/helpers.bash`.
- **Untrusted input.** Validate names before they reach SQL, config files or `rm`. Database passwords and SQL go through a private option file and stdin, never through arguments.
- Code, comments, messages and docs are in English.

## What the tests cannot see

- Containers have no systemd; `tests/integration/run.sh` emulates `systemctl`. Unit settings (`ProtectHome`, database initialization in `ExecStartPre`) are invisible there: read the distribution's unit file when they matter.
- Let's Encrypt and SELinux are only stubbed or skipped.
- The WordPress, PrestaShop and Laravel installers have no tests: they download from the network.
