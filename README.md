# Pilcrow

A native macOS app for reviewing git diffs side by side, and asking a coding agent about, or to change,
the lines you select.

## Getting started

1. Open `Pilcrow.xcodeproj` in Xcode 27.2 or later.
2. Run `make setup` once to install the git hooks, and `brew install swiftlint` if you don't have it.
3. Build and run the `Pilcrow` scheme.

See [CLAUDE.md](CLAUDE.md) for the module layout and conventions, and [docs/adr](docs/adr) for decisions.

## Releasing

Push a version tag, for example `git tag v0.1.0 && git push origin v0.1.0`. The Release workflow
builds `Pilcrow.dmg` and publishes it on the public `sohandotgit/pilcrow-site` repository, where the
website's download button points. It needs the `SITE_RELEASE_TOKEN` secret; Developer ID signing
and notarization switch on when their secrets are added. See
[ADR 0006](docs/adr/0006-release-from-the-public-site-repository.md) and
`.github/workflows/release.yml`.
