#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${APP_VERSION:-0.1.0}"
IDENTITY="${SIGN_IDENTITY:-}"

if [ -z "$IDENTITY" ]; then
  IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null \
    | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -1 || true)
fi

if [ -z "$IDENTITY" ]; then
  if [ "${ALLOW_ADHOC:-0}" = "1" ]; then
    IDENTITY="-"
    echo "Warning: No Developer ID certificate found; packaging ad-hoc build (ALLOW_ADHOC=1)." >&2
  else
    echo "Error: No 'Developer ID Application' certificate found in keychain." >&2
    echo "Run from your host Terminal with keychain unlocked, or pass ALLOW_ADHOC=1 for local testing." >&2
    exit 1
  fi
fi

echo "Building and signing LAN Access ${VERSION} with: ${IDENTITY}"
APP_VERSION="$VERSION" SIGN_IDENTITY="$IDENTITY" bash scripts/build.sh

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R out/LANAccess.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"

DMG="out/LANAccess-${VERSION}.dmg"
rm -f "$DMG" "${DMG}.sha256"
hdiutil create -volname "LAN Access ${VERSION}" -srcfolder "$STAGE" -ov -format UDZO "$DMG"

if [ "$IDENTITY" != "-" ]; then
  codesign --force --sign "$IDENTITY" --timestamp "$DMG"
fi

if [ -n "${NOTARY_PROFILE:-}" ] && [ "$IDENTITY" != "-" ]; then
  echo "Submitting DMG for notarization using profile: ${NOTARY_PROFILE}"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
  xcrun stapler validate "$DMG"
fi

(cd out && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
echo "Package ready: $DMG"
cat "${DMG}.sha256"
