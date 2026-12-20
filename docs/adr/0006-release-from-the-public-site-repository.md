# 0006: Release ad-hoc signed DMGs from the public site repository

- Status: Accepted
- Date: 2026-12-20

## Context

Loupe should be downloadable before there is an Apple Developer ID. This repository is private, so
its GitHub Releases can't be downloaded by the public. The marketing site already lives in the
public `sohandotgit/loupe-site` repository. Without a Developer ID, the app can only be ad-hoc
signed and can't be notarized, so Gatekeeper stops it on first launch.

## Decision

A version tag (`v0.1.0`) runs `.github/workflows/release.yml`. It archives the app, signs it with
`scripts/release/build-dmg.sh`, packages `Loupe.dmg`, and publishes it as a GitHub Release on
`loupe-site` with a fine-grained token (`SITE_RELEASE_TOKEN`). The asset is always named
`Loupe.dmg`, so the site links to `releases/latest/download/Loupe.dmg` and never changes.

Signing is chosen by the environment, not by a second pipeline. With no Developer ID secrets the
app is ad-hoc signed and the release notes explain how to open it the first time. With the
`DEVELOPER_ID_*` and `NOTARY_*` secrets the same script signs with the hardened runtime, notarizes
and staples, and the notes drop the workaround.

## Consequences

Anyone can download Loupe today, at the cost of one Privacy & Security confirmation. Homebrew casks
and Sparkle updates wait for the Developer ID, since both need a signed, notarized app. Releases
live apart from the source, so the release tag in `loupe-site` points at site commits, not Loupe
commits; the build number is the workflow run number. Moving releases elsewhere later means
changing the site's download link and this workflow's publish job.
