#!/bin/sh
# Prints the release notes for a version.
#   Usage: scripts/release/release-notes.sh <version> <signed: true|false> <sha256-file>
set -eu

version=$1
signed=$2
checksum=$(cut -d ' ' -f 1 "$3")

cat <<NOTES
Pilcrow $version for macOS 26 or later, on Apple silicon and Intel Macs.

Download **Pilcrow.dmg** below, open it and drag Pilcrow to Applications.
NOTES

if [ "$signed" != "true" ]; then
    cat <<'NOTES'

### Opening Pilcrow the first time

This build is not signed with an Apple Developer ID yet, so macOS stops it the first time you open it.

1. Open Pilcrow from Applications. macOS says it can't verify the app. Click **Done**.
2. Open **System Settings > Privacy & Security**, scroll down to the message about Pilcrow and click **Open Anyway**.
3. Confirm with your password or Touch ID. After that, Pilcrow opens normally.

Or run this once in Terminal:

```
xattr -dr com.apple.quarantine /Applications/Pilcrow.app
```
NOTES
fi

cat <<NOTES

SHA-256 of Pilcrow.dmg: \`$checksum\`
NOTES
