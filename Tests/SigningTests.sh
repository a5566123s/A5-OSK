#!/bin/bash
set -euo pipefail
app="$1"
work=$(mktemp -d "${TMPDIR:-/tmp}/a5osk-update.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
next="$work/A5 OSK.app"
ditto "$app" "$next"
plist="$next/Contents/Info.plist"
build=$(plutil -extract CFBundleVersion raw "$plist")
plutil -replace CFBundleVersion -string "$((build + 1))" "$plist"
/bin/bash Tools/signing.sh "${@:2}" sign "$next"
hash() { codesign -dvv "$1" 2>&1 | sed -n 's/^CDHash=//p'; }
dr() { codesign -d -r- "$1" 2>&1 | sed -n 's/^designated => //p'; }
before=$(hash "$app")
after=$(hash "$next")
expected=$(dr "$app")
[[ -n "$before" && -n "$after" && "$before" != "$after" ]]
[[ -n "$expected" && "$expected" == "$(dr "$next")" ]]
codesign --verify --strict -R="$expected" "$next"
codesign --verify --strict -R="$(dr "$next")" "$app"
codesign --force --sign - "$next"
if codesign --verify --strict -R="$expected" "$next" 2>/dev/null; then
    echo "ERROR: ad hoc build incorrectly matched A5 OSK" >&2
    exit 1
fi
echo "PASS: different code hashes, mutually matching signatures, ad hoc build rejected"
