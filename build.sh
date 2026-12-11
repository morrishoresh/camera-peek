#!/bin/bash
# Builds CameraPeek.app into ./build. Pass --install to copy it to /Applications and launch it.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP=build/CameraPeek.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O Sources/CameraPeek/LensArt.swift Tools/IconRenderer/main.swift -o build/icon-renderer
build/icon-renderer appicon build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
cp .build/release/CameraPeek "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
codesign --force --sign - "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    pkill -x CameraPeek || true
    # open fails with -600 while the old process is still registered; wait for it to exit.
    for _ in {1..50}; do pgrep -x CameraPeek >/dev/null || break; sleep 0.1; done
    rm -rf /Applications/CameraPeek.app
    cp -R "$APP" /Applications/
    open /Applications/CameraPeek.app
    echo "Installed and launched /Applications/CameraPeek.app"
fi
