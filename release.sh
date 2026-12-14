#!/bin/bash
# Run on the release Mac. Signing keys and the notary profile stay in Keychain.
set -euo pipefail
cd "$(dirname "$0")"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
work=${RELEASE_DIR:-.build/release-$version}
app="$work/Sightbar.app"
archive="Sightbar-$version-macOS-arm64.zip"
profile=${NOTARY_PROFILE:-Sightbar}

verify() {
  codesign --verify --deep --strict --verbose=2 "$1"
  codesign -dv --verbose=3 "$1" 2>&1 | grep '^Authority=Developer ID Application:'
  cmp Info.plist "$1/Contents/Info.plist"
  lipo -verify_arch arm64 "$1/Contents/MacOS/Sightbar"
}

case ${1:-} in
  submit)
    : "${SIGN_IDENTITY:?Set SIGN_IDENTITY to your Developer ID Application identity}"
    mkdir -p "$(dirname "$work")"
    mkdir "$work" # Keep previous submissions intact.
    SIGHTBAR_RELEASE=1 APP_OUTPUT="$app" ./build.sh
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$app"
    verify "$app"
    ditto -c -k --sequesterRsrc --keepParent "$app" "$work/submit.zip"
    xcrun notarytool submit "$work/submit.zip" -p "$profile" -f json > "$work/submission.json"
    plutil -extract id raw "$work/submission.json"
    echo "Run ./release.sh finish after Apple accepts the submission."
    ;;
  finish)
    id=$(plutil -extract id raw "$work/submission.json")
    xcrun notarytool info "$id" -p "$profile" -f json > "$work/status.json"
    status=$(plutil -extract status raw "$work/status.json")
    echo "Apple notarization status: $status"
    if [[ "$status" == "In Progress" ]]; then exit 2; fi
    xcrun notarytool log "$id" -p "$profile" "$work/notary-log.json"
    [[ "$status" == Accepted ]] || exit 1
    verify "$app"
    xcrun stapler staple "$app"
    ditto -c -k --sequesterRsrc --keepParent "$app" "$work/$archive"
    unpacked=$(mktemp -d "$work/check-XXXXXX")
    ditto -x -k "$work/$archive" "$unpacked"
    verify "$unpacked/Sightbar.app"
    xcrun stapler validate "$unpacked/Sightbar.app"
    spctl --assess --type execute -vv "$unpacked/Sightbar.app"
    syspolicy_check distribution "$unpacked/Sightbar.app"
    (cd "$work" && shasum -a 256 "$archive" > "$archive.sha256" && shasum -a 256 -c "$archive.sha256")
    echo "Verified $work/$archive"
    ;;
  *)
    echo 'Usage: ./release.sh submit | finish' >&2
    exit 1
    ;;
esac
