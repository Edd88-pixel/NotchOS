#!/bin/zsh
# Builds build/NotchOS.app: release binary, Now Playing helper, icon, signature.
set -euo pipefail
ROOT="${0:A:h:h}"
APP="$ROOT/build/NotchOS.app"
IDENTITY="${NOTCHOS_SIGN_IDENTITY:-Apple Development}"

cd "$ROOT"
swift build -c release --arch arm64 --product NotchOS
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --arch arm64 --show-bin-path)/NotchOS" "$APP/Contents/MacOS/NotchOS"
cp Support/Info.plist "$APP/Contents/Info.plist"

clang -dynamiclib -arch arm64 -fobjc-arc -O2 -Wno-arc-performSelector-leaks \
  -framework Foundation -framework AppKit \
  Helpers/NowPlayingBridge/NowPlayingBridge.m -o "$APP/Contents/Resources/NowPlayingBridge.dylib"
cp Helpers/NowPlayingBridge/now-playing.pl "$APP/Contents/Resources/now-playing.pl"

ICONSET="$ROOT/build/AppIcon.iconset"
swift scripts/make-icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign "$IDENTITY" "$APP/Contents/Resources/NowPlayingBridge.dylib"
codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"
echo "Built $APP"
