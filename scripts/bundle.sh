#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

identity="${SIGN_IDENTITY:-Aside Self-Signed}"
"$root/scripts/cert.sh" "$identity"

swift build -c release
bin=".build/release/Aside"
app="$root/Aside.app"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$bin" "$app/Contents/MacOS/Aside"
cp "$root/Info.plist" "$app/Contents/Info.plist"

codesign --force --identifier local.aside --sign "$identity" "$app"

echo "Built and signed $app"
