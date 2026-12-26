---
name: release
description: Validate Fidelius and push a tag for its GitHub Release workflow.
allowed-tools: Bash, Read
---

# Release Fidelius

Fidelius publishes GitHub Release archives for macOS and Linux. There is no npm package.

Before tagging:

```bash
make check
make site-build
make build-linux VERSION=x.y.z
git diff --check
git status --short --branch
```

Confirm `main` is pushed and clean, then:

```bash
make release-tag VERSION=x.y.z
```

The `v*` workflow builds, smoke-tests, and publishes:

- `fidelius-darwin-arm64.tar.gz`
- `fidelius-linux-amd64.tar.gz`
- `fidelius-linux-arm64.tar.gz`
- `fidelius-windows-amd64.zip`
- one `.sha256` file for each archive

The macOS archive includes the ad-hoc-signed `Fidelius.app`. The Linux archives include the GTK and Qt prompts.

Watch the platform jobs and the final publish job to completion. Verify all eight files before announcing the release.

GitHub writes the release notes, and they are the changelog. If users have to know about something, add it above them with `gh release edit vX.Y.Z --notes`.

`scripts/install.sh` goes live as soon as it is on `main`. When it needs something that only the new release has, push the tag first and `main` once the release is out.
