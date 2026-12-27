#!/bin/bash
# Uses the existing local signing key, never sets one up or launches a GUI.
set -euo pipefail
work=$(mktemp -d "${TMPDIR:-/tmp}/a5osk-brew-test.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
identity="$HOME/Library/Application Support/A5 OSK/Signing/identity.sha1"
[[ -s "$identity" ]] || { echo "Set up local signing before running this test." >&2; exit 1; }
support="$work/home/Library/Application Support/A5 OSK"
mkdir -p "$support/Signing" "$work/libexec"
cp "$identity" "$support/Signing/"
ln -s "$HOME/Library/Keychains" "$work/home/Library/Keychains"
export HOME="$work/home"
cp Tools/{signing,homebrew}.sh "$work/libexec/"
launch() { /bin/bash "$work/libexec/homebrew.sh" "$@"; }
portable="$work/libexec/A5 OSK.app"
ditto ".build/portable/A5 OSK.app" "$portable"
[[ "$(launch --path)" == "$(cd "$work/libexec" && pwd -P)/A5 OSK.app" ]]
launch --enable-signing
app=$(launch --path)
[[ "$app" == "$support/Homebrew/A5 OSK.app" ]]
ditto "$app" "$work/before.app"
requirement() { codesign -d -r- "$1" 2>&1 | sed -n 's/^designated => //p'; }
before=$(requirement "$app")
[[ -n "$before" ]]
check_access() {
    [[ "${1:-}" == "--check-accessibility" ]] || return 0
    local report="$work/access-$2.txt"
    open -W -n -g --stdout "$report" "$app" --args --check-accessibility
    cat "$report"
    grep -qx 'AXIsProcessTrusted=true' "$report"
    grep -qx 'CGPreflightPostEventAccess=true' "$report"
}
check_access "${1:-}" before
plist="$portable/Contents/Info.plist"
build=$(plutil -extract CFBundleVersion raw "$plist")
plutil -replace CFBundleVersion -string "$((build + 1))" "$plist"
codesign --force --sign - "$portable"
launch --enable-signing
[[ "$(launch --path)" == "$app" ]]
cmp "$plist" "$app/Contents/Info.plist"
after=$(requirement "$app")
[[ "$before" == "$after" ]]
codesign --verify --strict -R="$before" "$app"
codesign --verify --strict -R="$after" "$work/before.app"
check_access "${1:-}" after
if codesign --verify --strict -R="$before" "$portable" 2>/dev/null; then exit 1; fi
launch --enable-signing
mv "$support/Signing/identity.sha1" "$work/saved-pin"
if launch --enable-signing; then exit 1; fi
[[ ! -e "$support/Signing/identity.sha1" ]]
codesign --verify --strict -R="$before" "$app"
launch --disable-signing
[[ "$(launch --path)" != "$app" ]]
echo 'PASS: stable path, mutually compatible updates, ad hoc rejection, missing identity stops update, opt-out'
