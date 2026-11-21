#!/bin/bash
# Builds Claude Usage Bar.app. Usage: ./build.sh [install]
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build/Claude Usage Bar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/ClaudeUsageBar "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built: $APP"

if [[ "${1:-}" == "install" ]]; then
    mkdir -p "$HOME/Applications"
    pkill -x ClaudeUsageBar 2>/dev/null || true
    rm -rf "$HOME/Applications/Claude Usage Bar.app"
    cp -R "$APP" "$HOME/Applications/"
    open "$HOME/Applications/Claude Usage Bar.app"
    echo "Installed to ~/Applications and launched"
fi
