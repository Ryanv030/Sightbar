#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
compile() {
  xcrun swiftc "$@"
}
stage_widgets() {
  [[ "$app" == *.app/Contents ]] || exit 1
  rm -rf "$app/Resources/Widgets"
  mkdir -p "$app/Resources/Widgets"
  cp Examples/Canvas/*.json "$app/Resources/Widgets/"
}
local_minimum() {
  # Test and dev binaries compile for the local toolchain, including macOS 26 CI.
  local major
  major=$(sw_vers -productVersion | cut -d. -f1)
  plutil -replace LSMinimumSystemVersion -string "$major.0" "$app/Info.plist"
}
if [[ ${1:-} == test || ${1:-} == smoke || ${1:-} == runtime-test ]]; then
  sources=()
  for file in Sources/*.swift; do
    if [[ "$file" != "Sources/Main.swift" ]]; then sources+=("$file"); fi
  done
  if [[ "$1" == runtime-test ]]; then
    app=".build/Sightbar Runtime Tests.app/Contents"
    mkdir -p "$app/MacOS"
    cp Info.plist "$app/"
    plutil -replace CFBundleIdentifier -string io.github.sightbar.app.runtimechecks "$app/Info.plist"
    local_minimum
    stage_widgets
    SIGHTBAR_RELEASE=0 bash Runtime/build.sh "$app"
    compile "${sources[@]}" Tests/ScriptChecks.swift -o "$app/MacOS/Sightbar"
    exec "$app/MacOS/Sightbar"
  elif [[ "$1" == test ]]; then
    sources+=(Tests/TowerChecks.swift Tests/CanvasChecks.swift Experiments/StudioProviders/*.swift Tests/Checks.swift)
  elif [[ ${2:-} == --local || ${2:-} == --codex ]]; then
    sources+=(Experiments/StudioProviders/*.swift Experiments/ProviderSmoke.swift)
  else
    sources+=(Tests/Smoke.swift)
  fi
  compile "${sources[@]}" -o .build/checks
  shift
  exec .build/checks "$@"
fi
# Keep ad hoc local builds out of the release's bundle and privacy identity.
bundle="${APP_OUTPUT:-Sightbar Dev.app}"
if [[ ${SIGHTBAR_RELEASE:-0} == 1 ]]; then
  bundle="${APP_OUTPUT:-Sightbar.app}"
fi
app="$bundle/Contents"
mkdir -p "$app"/{Resources,MacOS}
cp Info.plist "$app/"
if [[ ${SIGHTBAR_RELEASE:-0} == 1 ]]; then
  target=$(/usr/libexec/PlistBuddy -c 'Print LSMinimumSystemVersion' Info.plist)
  compile -O -whole-module-optimization -target "arm64-apple-macosx$target" Sources/*.swift -o "$app/MacOS/Sightbar"
else
  local_minimum
  plutil -replace CFBundleIdentifier -string io.github.sightbar.app.dev "$app/Info.plist"
  plutil -replace CFBundleName -string "Sightbar Dev" "$app/Info.plist"
  compile Sources/*.swift -o "$app/MacOS/Sightbar"
fi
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
stage_widgets
bash Runtime/build.sh "$app"
plutil -lint "$app/Info.plist"
test -s "$app/Resources/Sightbar.icns"
if [[ ${SIGHTBAR_RELEASE:-0} != 1 ]]; then bash Runtime/verify.sh "$bundle" dev; fi
echo "Built $bundle"
