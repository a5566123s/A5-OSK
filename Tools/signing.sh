#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
name="A5 OSK Local Code Signing"
bundle=local.a5osk.keyboard
keychain="$HOME/Library/Keychains/login.keychain-db"
directory="$HOME/Library/Application Support/A5 OSK/Signing"
release=false
if [[ "${1:-}" == --release ]]; then
    shift
    release=true
    name="A5 OSK Release Signing"
    directory="$HOME/Library/Application Support/A5 OSK/ReleaseSigning"
    public_pin="$(dirname "$0")/release.sha1"
fi
pin="$directory/identity.sha1"
app="${2:-A5 OSK.app}"

fail() { echo "$*" >&2; exit 1; }

setup() {
    umask 077
    if $release && [[ -e "$public_pin" ]]; then
        fail "项目已经固定发布证书。请在原发布 Mac 上签名。"
    fi
    [[ -f "$keychain" ]] || fail "找不到登录钥匙串。"
    [[ ! -e "$pin" ]] || fail "已配置签名，请使用原身份构建。"
    if security find-certificate -c "$name" "$keychain" >/dev/null 2>&1; then
        fail "同名证书已存在。请核对并恢复原签名指纹，避免更换身份。"
    fi
    mkdir -p "$directory"
    work=$(mktemp -d "${TMPDIR:-/tmp}/a5osk-sign.XXXXXXXX")
    trap 'rm -f "$work/key.pem" "$work/cert.pem" "$work/identity.p12"; rmdir "$work"' EXIT
    local passphrase
    passphrase=$(openssl rand -hex 32)
    openssl req -x509 -newkey rsa:3072 -sha256 -passout fd:3 3<<<"$passphrase" -days 3650 \
        -subj "/CN=$name" -addext "basicConstraints=critical,CA:FALSE" \
        -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning" \
        -keyout "$work/key.pem" -out "$work/cert.pem"
    # The temporary import files are private to this user. Only codesign gets a key ACL.
    openssl pkcs12 -export -name "$name" -inkey "$work/key.pem" -in "$work/cert.pem" \
        -out "$work/identity.p12" -passin fd:3 -passout fd:4 3<<<"$passphrase" 4<<<"$passphrase"
    security import "$work/identity.p12" -k "$keychain" -f pkcs12 -P "$passphrase" -x -T /usr/bin/codesign
    openssl x509 -in "$work/cert.pem" -noout -fingerprint -sha1 | cut -d= -f2 | tr -d ':' > "$pin"
    if $release; then cp "$pin" "$public_pin"; fi
}

[[ "$1" != setup ]] || setup
[[ -f "$pin" ]] || fail "未配置签名。首次使用请运行 make setup-signing，已有身份请恢复原指纹。"
identity=$(cat "$pin")
[[ "$identity" =~ ^[A-F0-9]{40}$ ]] || fail "签名指纹格式错误。"
if $release; then
    cmp -s "$pin" "$public_pin" || fail "发布证书与仓库中固定的指纹不一致，停止签名。"
    if [[ "$1" == sign-image || "$1" == verify-image ]]; then bundle=local.a5osk.keyboard.dmg; fi
fi
# Apple uses the certificate's SHA-1 fingerprint as the identity selector.
requirement="identifier \"$bundle\" and certificate leaf = H\"$identity\""

verify() {
    codesign --verify --strict --all-architectures -R="$requirement" "$1"
    local dr
    dr=$(codesign -d -r- "$1" 2>&1 | sed -n 's/^designated => //p')
    [[ "$dr" == "$(csreq -r="$requirement" -t)" ]] || fail "签名指定要求不匹配：$dr"
}

case "$1" in
    setup) echo "已创建签名身份 ${name}。" ;;
    sign)
        [[ $(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist") == "$bundle" ]] || fail "应用标识不匹配。"
        codesign --force --keychain "$keychain" --sign "$identity" --timestamp=none \
            -r "=designated => $requirement" "$app"
        verify "$app" ;;
    verify) verify "$app" ;;
    sign-image|verify-image)
        $release && [[ "$app" == *.dmg ]] || fail "需要发布身份和 DMG 路径。"
        if [[ "$1" == sign-image ]]; then
            codesign --force --keychain "$keychain" --sign "$identity" --identifier "$bundle" \
                --timestamp=none -r "=designated => $requirement" "$app"
        fi
        verify "$app" ;;
    *) fail "usage: $0 [--release] setup|sign|verify|sign-image|verify-image [path]" ;;
esac
