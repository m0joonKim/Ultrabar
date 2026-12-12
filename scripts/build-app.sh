#!/bin/bash
# Builds Ultrabar.app and a zip of it in dist/.
#
#   scripts/build-app.sh [version]
#
# Environment:
#   SIGN_IDENTITY        A "Developer ID Application" identity to sign with.
#                        Without one, the app is signed ad hoc, for this Mac.
#   NOTARY_PROFILE       A notarytool keychain profile; when set, the zip is
#                        notarized and the app stapled.
#   BUNDLE_IDENTIFIER    Defaults to io.github.ultrabar.Ultrabar.
#   UNIVERSAL=0          Build for this Mac's architecture only.
set -euo pipefail

cd "$(dirname "$0")/.."
VERSION="${1:-$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)}"
VERSION="${VERSION:-0.0.0}"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
BUNDLE_IDENTIFIER="${BUNDLE_IDENTIFIER:-io.github.ultrabar.Ultrabar}"
APP="dist/Ultrabar.app"

if [[ "${UNIVERSAL:-1}" == 1 ]]; then
  ARCHS=(arm64 x86_64)
else
  ARCHS=("$(uname -m)")
fi

echo "Building Ultrabar $VERSION ($BUILD_NUMBER) for ${ARCHS[*]}"
# One build per architecture, joined with lipo: building several at once
# needs Xcode, while this works with the Command Line Tools alone.
BIN_DIR="$(mktemp -d)"
trap 'rm -rf "$BIN_DIR"' EXIT
for product in Ultrabar ultractl; do
  slices=()
  for arch in "${ARCHS[@]}"; do
    swift build -c release --product "$product" --triple "$arch-apple-macosx14.0"
    slices+=("$(swift build -c release --triple "$arch-apple-macosx14.0" --show-bin-path)/$product")
  done
  lipo -create "${slices[@]}" -output "$BIN_DIR/$product"
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Ultrabar" "$APP/Contents/MacOS/Ultrabar"
# The command-line tool ships inside the app; the README says how to link it.
cp "$BIN_DIR/ultractl" "$APP/Contents/MacOS/ultractl"
# Drawn by scripts/make-icon.swift.
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Read by the system perl for Now Playing; see Adapter/MediaRemoteAdapter.m.
clang -dynamiclib -fobjc-arc -O2 -Wall -mmacosx-version-min=14.0 \
  $(printf -- "-arch %s " "${ARCHS[@]}") -framework Foundation \
  Adapter/MediaRemoteAdapter.m -o "$APP/Contents/Resources/MediaRemoteAdapter.dylib"
sed -e "s/\$(BUNDLE_IDENTIFIER)/$BUNDLE_IDENTIFIER/" \
    -e "s/\$(VERSION)/$VERSION/" \
    -e "s/\$(BUILD_NUMBER)/$BUILD_NUMBER/" \
    Resources/Info.plist > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$APP/Contents/Resources/MediaRemoteAdapter.dylib"
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP/Contents/MacOS/ultractl"
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
else
  codesign --force --sign - "$APP/Contents/Resources/MediaRemoteAdapter.dylib"
  codesign --force --sign - "$APP/Contents/MacOS/ultractl"
  codesign --force --sign - "$APP"
fi
codesign --verify --strict "$APP"

ZIP="dist/Ultrabar-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
fi

echo "Built $APP and $ZIP"
