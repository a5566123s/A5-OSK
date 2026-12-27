#!/bin/bash
# Installed alongside the formula's portable app and signing.sh in libexec.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
libexec=$(cd "$(dirname "$0")" && pwd -P)
source_app="$libexec/A5 OSK.app"
support="$HOME/Library/Application Support/A5 OSK"
state="$support/Homebrew"
pin="$support/Signing/identity.sha1"
signed_app="$state/A5 OSK.app"
enabled="$state/enabled"
fail() { echo "$*" >&2; exit 1; }

sync_app() (
    umask 077
    mkdir -p "$state"
    mkdir "$state/updating" 2>/dev/null || fail "Signing already in progress. If interrupted, remove the empty directory $state/updating and retry."
    work=""
    cleanup() {
        if [[ -n "$work" ]]; then
            if [[ -d "$work/previous.app" && ! -e "$signed_app" ]]; then
                mv "$work/previous.app" "$signed_app" || return 1
            fi
            rm -rf "$work"
        fi
        rmdir "$state/updating"
    }
    trap cleanup EXIT
    if [[ -f "$enabled" ]]; then
        cmp -s "$pin" "$enabled" || fail "Signing identity missing or changed. Restore the original identity before updating."
    elif [[ ! -e "$pin" ]]; then
        echo "Creating a local A5 OSK signing key in the login keychain."
        /bin/bash "$libexec/signing.sh" setup
    fi
    codesign --verify --strict "$source_app"
    local digest
    digest=$(shasum -a 256 "$source_app/Contents/MacOS/A5 OSK" | cut -d' ' -f1)
    if [[ -f "$enabled" && -f "$state/digest" && $(cat "$state/digest") == "$digest" ]]; then
        /bin/bash "$libexec/signing.sh" verify "$signed_app"
        return
    fi

    # Stage and verify before replacing the previous working copy. Keep the
    # signed app outside the versioned Cellar and never change the formula.
    work=$(mktemp -d "$state/update.XXXXXXXX")
    ditto "$source_app" "$work/A5 OSK.app"
    /bin/bash "$libexec/signing.sh" sign "$work/A5 OSK.app"
    cp "$pin" "$work/enabled"
    printf '%s\n' "$digest" > "$work/digest"
    if [[ -e "$signed_app" ]]; then
        /bin/bash "$libexec/signing.sh" verify "$signed_app"
        mv "$signed_app" "$work/previous.app"
    fi
    mv "$work/A5 OSK.app" "$signed_app"
    mv -f "$work/digest" "$state/digest"
    mv -f "$work/enabled" "$enabled"
)

app="$source_app"
if [[ -f "$enabled" ]]; then app="$signed_app"; fi
[[ $# -le 1 ]] || fail "Expected at most one argument."
case "${1:-}" in
    --enable-signing)
        sync_app
        printf 'Local signing enabled. Run a5-osk and grant Accessibility to %s\n' "$signed_app" ;;
    --disable-signing)
        rm -f "$enabled"
        echo 'Local signing disabled. Your key and signed copy were retained.' ;;
    --path) printf '%s\n' "$app" ;;
    --version) plutil -extract CFBundleShortVersionString raw "$source_app/Contents/Info.plist" ;;
    "")
        if [[ -f "$enabled" ]]; then sync_app; fi
        exec open "$app" ;;
    *) fail 'Usage: a5-osk [--enable-signing | --disable-signing | --path | --version]' ;;
esac
