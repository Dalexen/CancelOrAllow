#!/bin/bash
#
# Builds CancelOrAllow for one processor type and packages it as a zip.
#
#   scripts/build.sh arm64     Apple silicon
#   scripts/build.sh x86_64    Intel
#
# Each run uses its own build folder, so both can run at the same time.
#
# Set SIGN_IDENTITY to sign with a certificate, for example:
#   SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" scripts/build.sh arm64
# Without it the app is signed ad hoc: it works, but has no verified developer.

set -euo pipefail
cd "$(dirname "$0")/.."

arch="${1:-}"
case "$arch" in
  arm64)  label="Apple-Silicon" ;;
  x86_64) label="Intel" ;;
  *) echo "usage: $0 arm64|x86_64" >&2; exit 64 ;;
esac

version="$(tr -d '[:space:]' < VERSION)"
identity="${SIGN_IDENTITY:--}"
work=".build/release-$arch"
app="$work/bundle/CancelOrAllow.app"
zip="dist/CancelOrAllow-$version-$label.zip"

# 1. Compile for exactly one architecture.
options=(--configuration release --arch "$arch" --scratch-path "$work" --product CancelOrAllow)
swift build "${options[@]}"
binary="$(swift build "${options[@]}" --show-bin-path)/CancelOrAllow"


# 2. Assemble the app bundle.
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" dist
cp "$binary" "$app/Contents/MacOS/"
strip -x "$app/Contents/MacOS/CancelOrAllow"

#    SwiftPM records the oldest supported macOS as the SDK version. macOS reads
#    that as "built for macOS 14" and turns Liquid Glass off, so record the SDK
#    that was really used.
sdk="$(xcrun --sdk macosx --show-sdk-version)"
if (( ${sdk%%.*} < 26 )); then
  echo "error: Liquid Glass needs Xcode 26 or later (found the macOS $sdk SDK)" >&2
  exit 1
fi
xcrun vtool -set-build-version macos 14.0 "$sdk" -replace \
  -output "$app/Contents/MacOS/CancelOrAllow" "$app/Contents/MacOS/CancelOrAllow"

cp Resources/Info.plist "$app/Contents/"
plutil -replace CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$version" "$app/Contents/Info.plist"

# 3. Compile the icon. This produces the Liquid Glass icon for macOS 26 and
#    later, and a classic icon for earlier versions.
xcrun actool Resources/AppIcon.icon --compile "$app/Contents/Resources" \
  --app-icon AppIcon --platform macosx --minimum-deployment-target 14.0 \
  --output-partial-info-plist "$work/icon.plist" > "$work/actool.log" \
  || { cat "$work/actool.log" >&2; exit 1; }

# 4. Sign. Hardened Runtime stops other software from injecting code into an
#    app that holds Full Disk Access.
timestamp=--timestamp
[[ "$identity" == "-" ]] && timestamp=--timestamp=none
codesign --force --options runtime "$timestamp" --sign "$identity" "$app"
codesign --verify --strict "$app"

# 5. Package.
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
echo "Built $zip ($(lipo -archs "$app/Contents/MacOS/CancelOrAllow"))"
