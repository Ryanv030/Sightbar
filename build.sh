#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
compile() {
  xcrun swiftc "$@"
}
if [[ ${1:-} == test || ${1:-} == smoke ]]; then
  sources=()
  for file in Sources/*.swift; do
    if [[ "$file" != "Sources/Main.swift" ]]; then sources+=("$file"); fi
  done
  suite=Checks
  if [[ "$1" == smoke ]]; then suite=Smoke; else sources+=(Tests/TowerChecks.swift); fi
  compile "${sources[@]}" "Tests/$suite.swift" -o .build/checks
  shift
  exec .build/checks "$@"
fi
bundle="${APP_OUTPUT:-Sightbar.app}"
app="$bundle/Contents"
mkdir -p "$app"/{Resources,MacOS}
cp Info.plist "$app/"
compile Sources/*.swift -o "$app/MacOS/Sightbar"
icons=.build/Sightbar.iconset
mkdir -p "$icons"
"$app/MacOS/Sightbar" --icon .build/icon.png
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" .build/icon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
  sips -z "$((size*2))" "$((size*2))" .build/icon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Resources/Sightbar.icns"
cp LICENSE ThirdPartyNotices.txt "$app/Resources/"
plutil -lint "$app/Info.plist"
test -s "$app/Resources/Sightbar.icns"
echo "Built $bundle"
