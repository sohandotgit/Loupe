#!/bin/bash
# Builds Pilcrow.app for release and packages it as a DMG.
#   Usage: scripts/release/build-dmg.sh <version> <build-number> <output-dir>
#
# Signing depends on the environment, so the same script serves both kinds of release:
#   - DEVELOPER_ID_IDENTITY unset: the app is ad-hoc signed. It runs, but Gatekeeper asks the user
#     to allow it the first time (System Settings > Privacy & Security > Open Anyway).
#   - DEVELOPER_ID_IDENTITY set (a "Developer ID Application: …" identity in the keychain): the app
#     and DMG are signed with it, with the hardened runtime and a secure timestamp. If
#     NOTARY_KEY_PATH, NOTARY_KEY_ID and NOTARY_ISSUER_ID are also set (an App Store Connect API
#     key), the DMG is notarized and the ticket stapled, so it opens with no warning.
#
# Writes <output-dir>/Pilcrow.dmg and <output-dir>/Pilcrow.dmg.sha256.
set -euo pipefail

if [ $# -ne 3 ]; then
    echo "usage: $0 <version> <build-number> <output-dir>" >&2
    exit 64
fi
version=$1
build_number=$2
output_dir=$3

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

identity=${DEVELOPER_ID_IDENTITY:-}

echo "Building Pilcrow $version ($build_number)"
# Xcode never signs here: the step below signs the finished app the same way in both modes.
set -o pipefail
xcodebuild archive \
    -project "$root/Pilcrow.xcodeproj" \
    -scheme Pilcrow \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -archivePath "$work/Pilcrow.xcarchive" \
    MARKETING_VERSION="$version" \
    CURRENT_PROJECT_VERSION="$build_number" \
    CODE_SIGNING_ALLOWED=NO \
    | if command -v xcbeautify > /dev/null; then xcbeautify; else cat; fi

app="$work/Pilcrow.xcarchive/Products/Applications/Pilcrow.app"
if [ ! -d "$app" ]; then
    echo "error: the archive has no Pilcrow.app at $app" >&2
    exit 1
fi

echo "Architectures: $(lipo -archs "$app/Contents/MacOS/Pilcrow")"

if [ -n "$identity" ]; then
    echo "Signing with $identity"
    sign_args=(--force --sign "$identity" --options runtime --timestamp)
else
    echo "Signing ad hoc (no Developer ID)"
    sign_args=(--force --sign - --timestamp=none)
fi

# Sign nested code first, innermost first, then the app itself. --deep is not used for signing:
# it skips code in non-standard places and hides which item failed.
while IFS= read -r -d '' item; do
    codesign "${sign_args[@]}" "$item"
done < <(find "$app/Contents" -depth \
    \( -name '*.framework' -o -name '*.dylib' -o -name '*.xpc' -o -name '*.appex' -o -name '*.app' \) \
    -print0)
codesign "${sign_args[@]}" "$app"
codesign --verify --strict --deep --verbose=2 "$app"

echo "Packaging the DMG"
stage="$work/dmg"
mkdir -p "$stage"
ditto "$app" "$stage/Pilcrow.app"
ln -s /Applications "$stage/Applications"

mkdir -p "$output_dir"
dmg="$output_dir/Pilcrow.dmg"
rm -f "$dmg"
hdiutil create -volname "Pilcrow" -srcfolder "$stage" -fs HFS+ -format UDZO -ov "$dmg"

if [ -n "$identity" ]; then
    codesign --force --sign "$identity" --timestamp "$dmg"
    if [ -n "${NOTARY_KEY_PATH:-}" ] && [ -n "${NOTARY_KEY_ID:-}" ] && [ -n "${NOTARY_ISSUER_ID:-}" ]; then
        echo "Notarizing"
        xcrun notarytool submit "$dmg" --wait \
            --key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID"
        xcrun stapler staple "$dmg"
        spctl --assess --type open --context context:primary-signature --verbose=2 "$dmg"
    else
        echo "warning: signed but not notarized; set NOTARY_KEY_PATH, NOTARY_KEY_ID and NOTARY_ISSUER_ID" >&2
    fi
fi

(cd "$output_dir" && shasum -a 256 Pilcrow.dmg > Pilcrow.dmg.sha256)
echo "Wrote $dmg"
cat "$output_dir/Pilcrow.dmg.sha256"
