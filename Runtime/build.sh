#!/bin/bash
set -euo pipefail
app=${1:?Expected an app Contents directory}
[[ "$app" == *.app/Contents ]] || exit 1
id=$(plutil -extract CFBundleIdentifier raw "$app/Info.plist").Drawing
service="$app/XPCServices/Drawing.xpc"
vendor=Vendor/quickjs-2026-06-04.tar.xz
digest=b376e839b322978313d929fd20663b11ba58b75df5a46c126dd19ea2fa70ad2a
echo "$digest  $vendor" | shasum -a 256 -c -
work=$(mktemp -d .build/engine.XXXXXX)
trap 'rm -rf "$work"' EXIT
tar -xf "$vendor" -C "$work"
src="$work/quickjs-2026-06-04"
rm -rf "$service"
mkdir -p "$service/Contents"/{Resources,MacOS}
cp Runtime/Info.plist "$service/Contents/"
plutil -replace CFBundleIdentifier -string "$id" "$service/Contents/Info.plist"
for field in CFBundleVersion CFBundleShortVersionString LSMinimumSystemVersion; do
  value=$(plutil -extract "$field" raw "$app/Info.plist")
  plutil -insert "$field" -string "$value" "$service/Contents/Info.plist"
done
cp Runtime/Drawing.js "$service/Contents/Resources/"
flags=()
sign=(-)
if [[ ${SIGHTBAR_RELEASE:-0} == 1 ]]; then
  target=$(plutil -extract LSMinimumSystemVersion raw "$app/Info.plist")
  flags+=(-target "arm64-apple-macosx$target")
  sign=("${SIGN_IDENTITY:?Signing identity required}" --timestamp)
fi
xcrun clang -O2 ${flags[@]+"${flags[@]}"} -I"$src" -DCONFIG_VERSION='"2026-06-04"' \
  "$src"/{quickjs,dtoa,libregexp,libunicode,cutils}.c Runtime/Worker.m \
  -fobjc-arc -framework Foundation -framework Security -o "$service/Contents/MacOS/Drawing"
codesign --force --options runtime --entitlements Runtime/Drawing.entitlements --sign "${sign[@]}" "$service"
codesign --verify --strict "$service"
