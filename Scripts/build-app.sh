#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

VERSION="${VERSION:-0.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
IDENTITY="${CODESIGN_IDENTITY:--}"
ARCHS="${ARCHS:-arm64 x86_64}"

# SwiftPM's single-command multi-arch build is unreliable on some Xcode
# versions, so build each arch separately and lipo them together.
BINARIES=()
RESOURCE_BIN_DIR=""
for arch in $ARCHS; do
  SCRATCH=".build-arch-$arch"
  swift build -c release --arch "$arch" --scratch-path "$SCRATCH"
  BIN_DIR="$(swift build -c release --arch "$arch" --scratch-path "$SCRATCH" --show-bin-path)"
  BINARIES+=("$BIN_DIR/TodoBar")
  if [ -z "$RESOURCE_BIN_DIR" ]; then
    RESOURCE_BIN_DIR="$BIN_DIR"
  fi
done

rm -rf dist
APP="dist/TodoBar.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

if [ "${#BINARIES[@]}" -gt 1 ]; then
  lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/TodoBar"
else
  cp "${BINARIES[0]}" "$APP/Contents/MacOS/TodoBar"
fi

# SwiftPM resource bundles (en/tr Localizable.strings) must ship next to the
# main bundle so the app can find them at runtime. Xcode's SwiftPM emits flat
# bundles (Info.plist at the bundle root) on some versions; normalise them to
# the macOS Contents/Resources layout that Bundle(url:) expects.
normalize_resource_bundle() {
  local bundle="$1"
  [ -d "$bundle" ] || return 0
  [ -d "$bundle/Contents" ] && return 0
  [ -f "$bundle/Info.plist" ] || return 0

  local normalized="${bundle}.normalized"
  rm -rf "$normalized"
  mkdir -p "$normalized/Contents/Resources"
  mv "$bundle/Info.plist" "$normalized/Contents/Info.plist"
  find "$bundle" -mindepth 1 -maxdepth 1 -exec mv {} "$normalized/Contents/Resources/" \;
  rm -rf "$bundle" "$normalized/Contents/_CodeSignature" "$normalized/Contents/Resources/_CodeSignature"
  mv "$normalized" "$bundle"
}

for bundle in "$RESOURCE_BIN_DIR"/*.bundle; do
  [ -d "$bundle" ] || continue
  name="$(basename "$bundle")"
  cp -R "$bundle" "$APP/Contents/Resources/$name"
  normalize_resource_bundle "$APP/Contents/Resources/$name"
done

if [ -f assets/AppIcon.icns ]; then
  cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key>
	<string>TodoBar</string>
	<key>CFBundleIdentifier</key>
	<string>dev.erdemuslu.todobar</string>
	<key>CFBundleName</key>
	<string>TodoBar</string>
	<key>CFBundleDisplayName</key>
	<string>TodoBar</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${VERSION}</string>
	<key>CFBundleVersion</key>
	<string>${BUILD_NUMBER}</string>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleLocalizations</key>
	<array>
		<string>en</string>
		<string>tr</string>
	</array>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>LSMinimumSystemVersion</key>
	<string>14.0</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
</dict>
</plist>
PLIST

printf 'APPL????' > "$APP/Contents/PkgInfo"

codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --verbose "$APP"

echo "Built $APP (version $VERSION, archs: $ARCHS)"
