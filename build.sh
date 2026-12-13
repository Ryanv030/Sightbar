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
"$app/MacOS/Sightbar" --icon .build/icon.png --compact-icon .build/icon-compact.png
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    pixels=$((size * scale))
    sourceIcon=.build/icon.png
    suffix=""
    if (( pixels <= 32 )); then sourceIcon=.build/icon-compact.png; fi
    if (( scale == 2 )); then suffix="@2x"; fi
    sips -z "$pixels" "$pixels" "$sourceIcon" --out "$icons/icon_${size}x${size}${suffix}.png" >/dev/null
  done
done
iconutil -c icns "$icons" -o "$app/Resources/Sightbar.icns"
cp LICENSE ThirdPartyNotices.txt "$app/Resources/"
plutil -lint "$app/Info.plist"
test -s "$app/Resources/Sightbar.icns"
echo "Built $bundle"
