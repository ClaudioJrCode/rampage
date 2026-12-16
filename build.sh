#!/bin/bash
# Compila e monta o MenuBarStats.app. Use "./build.sh install" para copiar para /Applications.
set -euo pipefail
cd "$(dirname "$0")"

python3 tools/check_localizations.py
swift build -c release

APP=build/MenuBarStats.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/MenuBarStats "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
mkdir -p "$APP/Contents/Resources"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Pronto: $APP"

if [[ "${1:-}" == "install" ]]; then
    pkill -x MenuBarStats && sleep 1 || true
    rm -rf /Applications/MenuBarStats.app
    cp -R "$APP" /Applications/
    echo "Instalado em /Applications/MenuBarStats.app"
fi
