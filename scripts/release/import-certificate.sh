#!/bin/bash
# Imports the Developer ID certificate into a temporary keychain on a CI runner, and prints the
# signing identity for build-dmg.sh.
#   Usage: scripts/release/import-certificate.sh
#   Needs: DEVELOPER_ID_CERTIFICATE (base64 of the .p12) and DEVELOPER_ID_CERTIFICATE_PASSWORD.
set -euo pipefail

: "${DEVELOPER_ID_CERTIFICATE:?base64 of the Developer ID .p12 is missing}"
: "${DEVELOPER_ID_CERTIFICATE_PASSWORD:?the .p12 password is missing}"
: "${RUNNER_TEMP:?run this on a CI runner}"

keychain="$RUNNER_TEMP/release.keychain-db"
keychain_password=$(uuidgen)
p12="$RUNNER_TEMP/developer-id.p12"

echo "$DEVELOPER_ID_CERTIFICATE" | base64 --decode > "$p12"
security create-keychain -p "$keychain_password" "$keychain"
security set-keychain-settings -lut 21600 "$keychain"
security unlock-keychain -p "$keychain_password" "$keychain"
security import "$p12" -k "$keychain" -P "$DEVELOPER_ID_CERTIFICATE_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k "$keychain_password" "$keychain" > /dev/null
# Word splitting is wanted: each existing keychain is its own argument.
# shellcheck disable=SC2046
security list-keychains -d user -s "$keychain" $(security list-keychains -d user | tr -d '"')
rm -f "$p12"

identity=$(security find-identity -v -p codesigning "$keychain" \
    | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -n 1)
if [ -z "$identity" ]; then
    echo "error: the certificate has no Developer ID Application identity" >&2
    exit 1
fi
echo "$identity"
