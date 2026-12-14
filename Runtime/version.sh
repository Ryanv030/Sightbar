#!/bin/bash
# Print the release/tag version while keeping Apple's short version numeric.
set -euo pipefail
info=${1:-Info.plist}
version=$(plutil -extract CFBundleShortVersionString raw -expect string "$info")
[[ "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || exit 1
if plutil -type SightbarBeta "$info" >/dev/null 2>&1; then
  beta=$(plutil -extract SightbarBeta raw -expect integer "$info")
  [[ "$beta" =~ ^[1-9][0-9]*$ ]] || exit 1
  version="$version-beta.$beta"
fi
printf '%s\n' "$version"
