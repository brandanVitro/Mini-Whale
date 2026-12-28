#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=".build/Mini Whale.app"
bundle_id="${MINI_BUNDLE_ID:-local.MiniWhale}"
if [[ ! "$bundle_id" =~ ^[A-Za-z0-9.-]+$ ]]; then echo "Invalid bundle ID" >&2; exit 1; fi
suffix=""
testSource=""
if [[ "${1:-}" = "test" ]]; then
    app=".build/PanelTest.app"
    suffix=".test"
    testSource="Tests/PanelTest.swift"
fi
helper="$app/Contents/Helpers/MiniChat.app"
compile() {
    xcrun swiftc -module-cache-path .build/cache -swift-version 5 -target arm64-apple-macosx14.0 -Osize -whole-module-optimization -parse-as-library "$@"
}
mkdir -p .build
compile Sources/{Icon,Whale}.swift -o .build/icon
if [[ "${1:-}" == "icon" ]]; then
    .build/icon --png "${2:-2048}" .build/MiniWhale.png
    echo "Wrote .build/MiniWhale.png"
    exit 0
fi
mkdir -p "$app/Contents/"{MacOS,Resources} "$helper/Contents/"{MacOS,Resources}
plist() {
cat > "$1/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$bundle_id$suffix$4</string>
<key>CFBundleExecutable</key><string>$2</string>
<key>CFBundleDisplayName</key><string>$3</string>
<key>CFBundleName</key><string>$3</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>6</string>
<key>CFBundleShortVersionString</key><string>1.5</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
}
plist "$app" MiniWhale "Mini Whale" ""
plist "$helper" MiniChat "Mini Whale Chat" ".chat"
.build/icon "$app/Contents/Resources/AppIcon.icns" .build/preview.png "$helper/Contents/Resources/AppIcon.icns"
if [[ -n "$testSource" ]]; then set -- -D TESTING; else set --; fi
xcrun clang -target arm64-apple-macosx14.0 -Os -fobjc-arc -Wall -Wextra -framework Foundation Sources/ChargeControl.m -o "$app/Contents/Helpers/ChargeControl"
codesign --force -s - --options runtime "$app/Contents/Helpers/ChargeControl"
compile "$@" Sources/{Launcher,Whale,Battery,PowerSession,Awake,PanelState,ToolsPanel,ChargeLimit}.swift -o "$app/Contents/MacOS/MiniWhale"
if [[ -n "$testSource" ]]; then set -- -D TESTING "$testSource"; else set --; fi
compile -D CHAT_HELPER "$@" Sources/{Chat,Canvas,Navigation,Sea,OceanView,Whale,Rules,Battery,PanelState,ToolsPanel,ChargeLimit}.swift -o "$helper/Contents/MacOS/MiniChat"
codesign --force -s - --options runtime "$helper"
codesign --force -s - --options runtime "$app"
codesign --verify --strict --deep "$app"
