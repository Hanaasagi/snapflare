#!/usr/bin/env bash
# Creates the self-signed code-signing identity used for local SnapFlare builds.
#
# Run it once, yourself: it imports a certificate and private key into your login keychain and
# may ask for your password. Because the same certificate signs every build, the designated
# requirement stays the same and the Screen Recording permission survives rebuilds.
# Running it again is safe: it only creates what is missing and re-checks that signing works.
set -euo pipefail

NAME="${SNAPFLARE_SIGN_IDENTITY:-SnapFlare Local Development}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
# LibreSSL writes PKCS#12 files that `security import` accepts; a newer OpenSSL from a package
# manager may not.
OPENSSL=/usr/bin/openssl

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

has_identity() {
    security find-identity -p codesigning "$KEYCHAIN" | grep -Fq "\"$NAME\""
}

can_sign() {
    cp /usr/bin/true "$WORK/probe"
    codesign --force --sign "$NAME" "$WORK/probe" > /dev/null 2>&1
}

create_identity() {
    cat > "$WORK/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF
    local password
    password="$("$OPENSSL" rand -hex 16)"
    "$OPENSSL" req -x509 -newkey rsa:2048 -nodes -days 3650 \
        -config "$WORK/cert.cnf" -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2> /dev/null
    "$OPENSSL" pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
        -out "$WORK/identity.p12" -passout "pass:$password"
    security import "$WORK/identity.p12" -k "$KEYCHAIN" -P "$password" -T /usr/bin/codesign
}

if has_identity; then
    echo "Identity \"$NAME\" already exists."
else
    create_identity
    echo "Created identity \"$NAME\"."
fi

echo "Checking that codesign can use it."
echo "If macOS asks whether codesign may use the key, choose Always Allow."
if ! can_sign; then
    echo "macOS does not trust the certificate for code signing yet; it will ask for your password."
    security find-certificate -c "$NAME" -p "$KEYCHAIN" > "$WORK/cert.pem"
    security add-trusted-cert -r trustRoot -p codeSign "$WORK/cert.pem"
    if ! can_sign; then
        echo "error: codesign still cannot sign with \"$NAME\"." >&2
        exit 1
    fi
fi

echo "Ready. Build the app with: make app"
