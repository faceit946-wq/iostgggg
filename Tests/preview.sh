#!/bin/bash
set -euo pipefail
out="$RUNNER_TEMP/extra"
app="$RUNNER_TEMP/ExtraPreview.app"
mkdir -p "$app" "$RUNNER_TEMP/screens"
device=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; print(next(d["udid"] for os,ds in reversed(list(json.load(sys.stdin)["devices"].items())) if ".iOS-" in os for d in ds if d["name"]=="iPhone 17"))')
xcrun simctl boot "$device"
# Give the CI harness access to the actual views, keeping production visibility private.
sed -i '' -e 's/^private struct ExtraHome:/struct ExtraHome:/' -e 's/^private struct LibraryView:/struct LibraryView:/' "$out/ExtraPanel.swift"
xcrun --sdk iphonesimulator swiftc -target "$(uname -m)-apple-ios15.0-simulator" "$out"/*.swift Tests/Preview.swift -o "$app/ExtraPreview"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ExtraPreview</string>
<key>CFBundleIdentifier</key><string>org.extragram.cipreview</string>
<key>CFBundleName</key><string>extragram</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
</dict></plist>
PLIST
codesign --force --sign - "$app"
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$app"
for screen in message settings library; do
  xcrun simctl launch --terminate-running-process "$device" org.extragram.cipreview "$screen"
  shot="$RUNNER_TEMP/screens/$screen.png"
  # shortcut: a blank frame on this iPhone 17 is 75 KB, use UI assertions for other devices.
  for attempt in {1..12}; do
    sleep 5
    xcrun simctl io "$device" screenshot "$shot"
    if [ "$(stat -f %z "$shot")" -gt 120000 ]; then break; fi
  done
  test "$(stat -f %z "$shot")" -gt 120000
done
