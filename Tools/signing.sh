#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
name="A5 OSK Local Code Signing"
bundle=local.a5osk.keyboard
keychain="$HOME/Library/Keychains/login.keychain-db"
directory="$HOME/Library/Application Support/A5 OSK/Signing"
pin="$directory/identity.sha1"
app="${2:-A5 OSK.app}"

fail() { echo "$*" >&2; exit 1; }

setup() {
    umask 077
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
}

[[ "$1" != setup ]] || setup
[[ -f "$pin" ]] || fail "未配置签名。首次使用请运行 make setup-signing，已有身份请恢复原指纹。"
identity=$(cat "$pin")
[[ "$identity" =~ ^[A-F0-9]{40}$ ]] || fail "签名指纹格式错误。"
# Apple uses the certificate's SHA-1 fingerprint as the identity selector.
requirement="identifier \"$bundle\" and certificate leaf = H\"$identity\""

verify() {
    codesign --verify --strict -R="$requirement" "$1"
    local dr
    dr=$(codesign -d -r- "$1" 2>&1 | sed -n 's/^designated => //p')
    [[ "$dr" == "$(csreq -r="$requirement" -t)" ]] || fail "签名指定要求不匹配：$dr"
}

case "$1" in
    setup) echo "已创建 A5 OSK 的本机签名身份。" ;;
    sign)
        [[ $(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist") == "$bundle" ]] || fail "应用标识不匹配。"
        codesign --force --keychain "$keychain" --sign "$identity" --timestamp=none \
            -r "=designated => $requirement" "$app"
        verify "$app" ;;
    verify) verify "$app" ;;
    *) fail "usage: $0 setup|sign|verify [app]" ;;
esac
