#!/bin/bash
# Run bundled examples only, using sample readings in a throwaway directory.
set -euo pipefail
app=$1/Contents
work=$(mktemp -d "${TMPDIR:-/tmp}/sightbar-samples.XXXXXX")
trap 'rm -rf "$work"' EXIT
for design in "$app"/Resources/Widgets/*.json; do
  png="$work/$(basename "$design" .json).png"
  "$app/MacOS/Sightbar" --preview-widget "$design" "$png" --run-script
  test -s "$png"
done
