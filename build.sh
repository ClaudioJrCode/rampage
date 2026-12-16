#!/bin/bash
# Compila e monta o RAMpage.app. Use "./build.sh install" para copiar para /Applications.
set -euo pipefail
cd "$(dirname "$0")"

python3 tools/check_localizations.py
swift build -c release

APP=build/RAMpage.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/RAMpage "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
mkdir -p "$APP/Contents/Resources"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Pronto: $APP"

if [[ "${1:-}" == "install" ]]; then
    pkill -x RAMpage && sleep 1 || true
    rm -rf /Applications/RAMpage.app
    cp -R "$APP" /Applications/
    echo "Instalado em /Applications/RAMpage.app"
fi
