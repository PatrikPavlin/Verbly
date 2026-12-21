#!/usr/bin/env bash
# One time: creates the free, self-signed certificate that signs every Verbly release.
#
#   scripts/make-signing-certificate.sh
#
# Why: macOS remembers Verbly's Microphone, Accessibility and Input Monitoring permissions
# by its signature. An ad-hoc signature is new with every build, so after each update macOS
# forgets them. Signed with the same certificate every time, Verbly keeps them.
# (Users still click "Open Anyway" once per download; only the paid Apple Developer ID
# removes that. See RELEASING.md.)
#
# What it does:
#   1. Creates the certificate "Verbly Release Signing" (valid 20 years) with macOS's openssl.
#   2. Adds it to your login keychain, so scripts/build-release.sh signs with it.
#   3. Saves a backup in ~/Verbly-signing/ (verbly-signing.p12 and password.txt) and helps you
#      copy both into GitHub secrets, so the GitHub release build signs with it too.
#
# Keep ~/Verbly-signing/ private and never commit it: whoever has it can sign apps as Verbly.
# If you lose it, a new certificate works too, but every user then grants the permissions once more.
set -euo pipefail

NAME="Verbly Release Signing"
OUT="${VERBLY_SIGNING_DIR:-$HOME/Verbly-signing}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
P12="$OUT/verbly-signing.p12"
# macOS's own openssl (LibreSSL). Homebrew's OpenSSL 3 makes .p12 files that
# `security import` cannot read.
OPENSSL=/usr/bin/openssl

# The name from before the app was renamed. scripts/build-release.sh signs with it too.
OLD_NAME="Murmur Release Signing"

if security find-certificate -c "$OLD_NAME" "$KEYCHAIN" >/dev/null 2>&1; then
    echo "The certificate \"$OLD_NAME\" (from before the rename) is in your login keychain."
    echo "scripts/build-release.sh signs with it, so there is nothing to do. Keep using it:"
    echo "a new certificate makes every user grant the permissions once more."
    exit 0
fi
if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
    echo "The certificate \"$NAME\" is already in your login keychain, so there is nothing to do."
    echo "Releases keep permissions only while they use the same certificate, so keep that one."
    exit 0
fi
if [ -e "$P12" ]; then
    echo "error: $P12 already exists. Import it instead of making a new certificate:" >&2
    echo "  security import \"$P12\" -k \"$KEYCHAIN\" -T /usr/bin/codesign" >&2
    echo "(it asks for the password in $OUT/password.txt)" >&2
    exit 1
fi

mkdir -p "$OUT"
chmod 700 "$OUT"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/cert.cnf" <<EOF
[req]
distinguished_name = dn
prompt = no
x509_extensions = ext

[dn]
CN = $NAME
O = Verbly

[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
subjectKeyIdentifier = hash
EOF

echo "==> Creating the certificate \"$NAME\""
"$OPENSSL" req -x509 -newkey rsa:2048 -nodes -days 7300 -sha256 \
    -config "$TMP/cert.cnf" -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null

PASSWORD="$("$OPENSSL" rand -hex 24)"
# Algorithms that `security import` reads on every macOS version.
"$OPENSSL" pkcs12 -export -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1 \
    -name "$NAME" -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
    -out "$P12" -passout "pass:$PASSWORD"
printf '%s\n' "$PASSWORD" > "$OUT/password.txt"
chmod 600 "$P12" "$OUT/password.txt"

echo "==> Adding it to your login keychain"
security import "$P12" -k "$KEYCHAIN" -P "$PASSWORD" -T /usr/bin/codesign >/dev/null

echo
echo "Done. The certificate is in your keychain and backed up in $OUT"
echo "The first time scripts/build-release.sh signs, macOS may ask whether codesign may use"
echo "the key: type your Mac password and click Always Allow."
echo
echo "Next: give the certificate to GitHub, so releases built there are signed the same way."
echo "On github.com/PatrikPavlin/Verbly: Settings > Secrets and variables > Actions >"
echo "New repository secret. Make two secrets:"
echo

if ! command -v pbcopy >/dev/null || [ ! -t 0 ]; then
    echo "  VERBLY_SIGNING_P12       the output of: base64 -i \"$P12\""
    echo "  VERBLY_SIGNING_PASSWORD  the text in:   $OUT/password.txt"
    exit 0
fi

read -r -p "Press Return to copy the first secret, VERBLY_SIGNING_P12, to the clipboard. "
base64 -i "$P12" | tr -d '\n' | pbcopy
echo "Copied. Name: VERBLY_SIGNING_P12, Secret: paste (Cmd+V). Then Add secret."
echo
read -r -p "Press Return to copy the second secret, VERBLY_SIGNING_PASSWORD. "
printf '%s' "$PASSWORD" | pbcopy
echo "Copied. Name: VERBLY_SIGNING_PASSWORD, Secret: paste (Cmd+V). Then Add secret."
echo
read -r -p "Press Return to clear the clipboard. "
printf '' | pbcopy
echo "All set. The next release (tag or scripts/build-release.sh) is signed with \"$NAME\"."
