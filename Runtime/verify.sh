#!/bin/bash
# Inspect the helper actually shipped inside this app, including its signature.
set -euo pipefail
app=$1/Contents
mode=${2:?Expected dev or release}
[[ "$mode" == dev || "$mode" == release ]] || exit 1
service="$app/XPCServices/Drawing.xpc"
helper="$service/Contents"
test -s "$helper/Resources/Drawing.js"
codesign --verify --strict "$service"
signature=$(codesign -dv --verbose=4 "$service" 2>&1)
runtime='^CodeDirectory .*flags=.*\(.*runtime.*\)'
grep -Eq "$runtime" <<< "$signature"
sandbox=$(codesign -d --entitlements - --xml "$service" 2>/dev/null |
  plutil -extract 'com\.apple\.security\.app-sandbox' raw -expect bool -)
[[ "$sandbox" == true ]]
identifier=$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")
[[ $(plutil -extract CFBundleIdentifier raw "$helper/Info.plist") == "$identifier.Drawing" ]]
for field in CFBundleVersion CFBundleShortVersionString LSMinimumSystemVersion; do
  expected=$(plutil -extract "$field" raw "$app/Info.plist")
  [[ $(plutil -extract "$field" raw "$helper/Info.plist") == "$expected" ]]
done
arch=$(uname -m)
if [[ "$mode" == release ]]; then
  arch=arm64
  host=$(codesign -dv --verbose=4 "$1" 2>&1)
  for details in "$host" "$signature"; do
    grep -q '^Authority=Developer ID Application:' <<< "$details"
    grep -Eq '^TeamIdentifier=[A-Z0-9]+$' <<< "$details"
    grep -q '^Timestamp=.' <<< "$details"
    grep -Eq "$runtime" <<< "$details"
  done
  [[ $(grep '^TeamIdentifier=' <<< "$host") == "$(grep '^TeamIdentifier=' <<< "$signature")" ]]
fi
lipo "$helper/MacOS/Drawing" -verify_arch "$arch"
lipo "$app/MacOS/Sightbar" -verify_arch "$arch"
expected=$(bash Runtime/version.sh "$app/Info.plist")
[[ $("$app/MacOS/Sightbar" --version) == "$expected" ]]
diff -qr -x .DS_Store Examples/Canvas "$app/Resources/Widgets"
echo "Verified $mode drawing service and widget resources for $expected."
