#!/bin/bash
set -euo pipefail

fail() {
    printf 'Error: %s\n' "$1" >&2
    exit 1
}

app='.build/universal/A5 OSK.app'
plist="$app/Contents/Info.plist"
[[ -f "$plist" ]] || fail "Missing app bundle: $app"

/bin/bash Tools/signing.sh --release verify "$app"
executable=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$plist")
case "$executable" in
    ''|.|..|*/*) fail 'Invalid CFBundleExecutable' ;;
esac
/usr/bin/lipo "$app/Contents/MacOS/$executable" -verify_arch arm64 x86_64 ||
    fail 'The app executable must contain arm64 and x86_64'

version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")
[[ "$version" =~ ^[0-9]+([.][0-9]+)*$ ]] || fail 'Invalid CFBundleShortVersionString'
name="A5-OSK-$version-universal.dmg"
archive="a5-osk-$version-macos-universal.tar.gz"
[[ ! -d ".build/$name" && ! -d ".build/$name.sha256" ]] ||
    fail 'An output path is a directory'

work=$(/usr/bin/mktemp -d .build/dmg.XXXXXXXX)
trap '/bin/rm -rf "$work"' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

stage="$work/stage"
staged_app="$stage/A5 OSK.app"
/bin/mkdir "$stage"
/usr/bin/ditto --norsrc --noextattr "$app" "$staged_app"
/usr/bin/codesign --verify --deep --strict --all-architectures "$staged_app"
/bin/ln -s /Applications "$stage/Applications"

/usr/bin/hdiutil create -srcfolder "$stage" -volname "A5 OSK $version" \
    -format UDZO "$work/$name"
/bin/bash Tools/signing.sh --release sign-image "$work/$name"
/usr/bin/hdiutil verify "$work/$name"
# Package the same signed app, plus the CLI and legacy local-signing helper.
cp Tools/homebrew.sh Tools/signing.sh "$stage/"
COPYFILE_DISABLE=1 /usr/bin/tar --uid 0 --gid 0 --uname root --gname wheel \
    -czf "$work/$archive" -C "$stage" 'A5 OSK.app' homebrew.sh signing.sh
(
    cd "$work"
    /usr/bin/shasum -a 256 "$name" > "$name.sha256"
    /usr/bin/shasum -a 256 "$archive" > "$archive.sha256"
)

/bin/mv -fh "$work/$name" ".build/$name"
/bin/mv -fh "$work/$name.sha256" ".build/$name.sha256"
/bin/mv -fh "$work/$archive" ".build/$archive"
/bin/mv -fh "$work/$archive.sha256" ".build/$archive.sha256"
printf '%s\n' ".build/$name" ".build/$archive"
