#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/Papurus Mail.app"

# The macOS 27 SDK in Command Line Tools declares @State as a macro whose plugin
# ships inside Xcode only. Building against the 26.5 SDK keeps the property
# wrapper form and produces the same Liquid Glass SwiftUI app.
SDK="${CORVID_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
if [ ! -d "$SDK" ]; then
  SDK="$(xcrun --sdk macosx --show-sdk-path)"
fi

ARCH="$(uname -m)"
TARGET="${ARCH}-apple-macos26.0"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

SOURCES=$(find Sources/Corvid -name '*.swift' | sort)
if [ "$CONFIG" = "debug" ]; then
  OPT_FLAGS=(-Onone -g)
else
  OPT_FLAGS=(-O)
fi

# shellcheck disable=SC2086
swiftc "${OPT_FLAGS[@]}" -parse-as-library -sdk "$SDK" -target "$TARGET" \
  $SOURCES -o "$APP/Contents/MacOS/Papurus"

cp Resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp -R Resources/web "$APP/Contents/Resources/web"
cp -R Resources/fonts "$APP/Contents/Resources/fonts"
if [ -f Resources/BrandLogo.png ]; then
  cp Resources/BrandLogo.png "$APP/Contents/Resources/BrandLogo.png"
fi
if [ -f Resources/Papurus.icns ]; then
  cp Resources/Papurus.icns "$APP/Contents/Resources/Papurus.icns"
fi
codesign --force --sign - --timestamp=none "$APP" >/dev/null 2>&1 || true

echo "Built $APP"
echo "SDK: $(basename "$SDK")"
du -sh "$APP" | awk '{print "Bundle size: " $1}'
