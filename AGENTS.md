# AGENTS.md

Fidelius lets agents securely ask humans for secrets through a native GUI without printing those secret values into the terminal or chat.

## Product contract

Keep Fidelius intentionally tiny.

- `fidelius ask [-m MESSAGE] NAME [NAME...]` opens the human prompt.
- On success, stdout contains **only** the path to a private temporary directory.
- The directory contains one file per requested secret, named exactly after the requested secret.
- Secret values must never be written to Fidelius stdout or stderr.
- Directories are mode `0700`; secret files are mode `0600`.
- Temporary sessions auto-delete after the configured timeout. Default: 5 minutes.
- `fidelius timeout [DURATION]` is the only persistent preference surface.
- Fidelius is not a secret manager and must not store credentials in provider-specific destinations such as Keychain, dotenv, GitHub, Vercel, etc. Agents use ordinary Unix tools after the handoff. The macOS prompt may relay the user's optional Keychain-saving request to the agent as a stderr message; Fidelius must never save to Keychain itself.
- Human interaction and downstream secret use are intentionally decoupled so agents can retry failed commands without asking the human again.
- Multiple concurrent invocations must remain independent.

## Architecture

- `cmd/fidelius/` — process entrypoint.
- `internal/app/` — command parsing, timeout config, private temporary sessions, auto-delete, and OS prompt adapters.
- `apps/macos/` — native AppKit GUI. Secret values return to Go through an inherited private file descriptor.
- `apps/linux/` contains GTK 4 and Qt Widgets helpers. Linux receives values through a dedicated inherited descriptor. Plasma prefers Qt, other desktops prefer GTK.
- Windows uses an in-process Win32 dialog and the resources in `apps/windows/`.
- `scripts/install.sh` — macOS/Linux installer served unchanged from the landing-page domain.
- `docs/` — self-contained Astro landing page.
- `.github/workflows/docs-deploy.yml` — path-filtered website deployment. Watch `docs/**`, root installer scripts and `vercel.json`; Git-triggered Vercel deployments are disabled. Use a project-scoped `VERCEL_TOKEN` Actions secret and `VERCEL_ORG_ID`/`VERCEL_PROJECT_ID` variables. Keep this out of the public README.
- `.github/workflows/` — macOS, Linux and Windows CI and tag-driven releases.

Installed macOS layout:

```text
~/.local/bin/fidelius
~/.local/bin/Fidelius.app
```

Installed Linux layout (the CLI symlink selects one checksum-specific package):

```text
~/.local/bin/fidelius
~/.local/bin/.fidelius-packages/<sha256>/{fidelius,fidelius-ui/}
```

Windows installs `fidelius.exe` under `%USERPROFILE%\.local\bin`.

## Commands

```bash
make check
make build
make build-macos
make build-linux
make build-linux-ui
make build-windows
make install-local
make site-build
```

Before pushing, run `make check`, `make site-build`, relevant release builds, and `git diff --check`.

## Distribution

macOS builds are for Apple silicon only. Their archive is still called `fidelius-darwin-universal.tar.gz`: the installer downloads every version by that name, and so do apps that bundle fidelius. Do not rename it.

The macOS app is ad-hoc signed with `codesign --sign -`. Release archives are installed through `curl` + `tar` after SHA-256 verification. Do not disable Gatekeeper or strip quarantine attributes.

Linux ships a static Go CLI and native GTK 4 and Qt 6 Widgets helpers. Windows ships a single amd64 console executable.
