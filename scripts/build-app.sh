#!/bin/bash
# Builds build/LyricBar.app. With --install, also copies it to /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

# A fixed identity keeps the "control Music" permission across rebuilds.
identity=$(security find-identity -v -p codesigning | awk '/^ *1\)/ {print $2}')
if [[ -z "$identity" ]]; then
    echo "No code signing identity found. Add an Apple ID in Xcode > Settings > Accounts." >&2
    exit 1
fi

swift build -c release --product LyricBar
products=$(swift build -c release --show-bin-path)

app=build/LyricBar.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$products/LyricBar" "$app/Contents/MacOS/"
cp Support/Info.plist "$app/Contents/"
if [[ -d Support/Fonts ]]; then cp -R Support/Fonts "$app/Contents/Resources/"; fi
codesign --force --sign "$identity" "$app"
echo "Built $app"

if [[ "${1:-}" == "--install" ]]; then
    rm -rf /Applications/LyricBar.app
    cp -R "$app" /Applications/
    echo "Installed /Applications/LyricBar.app"
fi
