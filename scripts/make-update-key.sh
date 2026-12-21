#!/usr/bin/env bash
# One time: creates the free key that signs Verbly's auto updates (Sparkle), so the app only
# installs updates that really come from you.
#
#   scripts/make-update-key.sh
#
# What it does:
#   1. Creates an EdDSA key pair with Sparkle's generate_keys and keeps the private key in your
#      login keychain (item "Private key for signing Sparkle updates", account "verbly").
#      If that key exists already, it is used again.
#   2. Writes the public key into Verbly/Info.plist (SUPublicEDKey). Commit that change: every
#      build after it checks updates against this key.
#   3. Saves a backup of the private key in ~/Verbly-signing/ and helps you copy it into the
#      GitHub secret SPARKLE_PRIVATE_KEY, so the GitHub release build can sign updates too.
#
# No Apple Developer ID is involved: this key is separate from the code signing certificate.
# Keep the private key private and never commit it: whoever has it can push updates to
# everyone's Verbly. If you lose it, users of the old key cannot auto update any more and
# have to download the next version by hand once.
set -euo pipefail

cd "$(dirname "$0")/.."
ACCOUNT=verbly
OUT="${VERBLY_SIGNING_DIR:-$HOME/Verbly-signing}"
BACKUP="$OUT/sparkle-private-key.txt"
PLIST=Verbly/Info.plist

if [ -f "$BACKUP" ] && ! scripts/sparkle-tool.sh generate_keys --account "$ACCOUNT" -p >/dev/null 2>&1; then
    echo "==> Importing the key from $BACKUP into your keychain"
    scripts/sparkle-tool.sh generate_keys --account "$ACCOUNT" -f "$BACKUP" >/dev/null
fi

echo "==> Creating the update key (or finding the one you made before)"
echo "    macOS may ask whether generate_keys may use the keychain: click Always Allow."
scripts/sparkle-tool.sh generate_keys --account "$ACCOUNT" >/dev/null
PUBLIC_KEY="$(scripts/sparkle-tool.sh generate_keys --account "$ACCOUNT" -p)"
if [ -z "$PUBLIC_KEY" ]; then
    echo "error: could not read the public key from the keychain" >&2
    exit 1
fi

CURRENT="$(/usr/libexec/PlistBuddy -c "Print :SUPublicEDKey" "$PLIST" 2>/dev/null || true)"
if [ "$CURRENT" = "$PUBLIC_KEY" ]; then
    echo "==> $PLIST already has this public key"
elif [ -n "$CURRENT" ]; then
    echo "error: $PLIST has another public key ($CURRENT)." >&2
    echo "Changing it means users of older versions cannot auto update. If you really want that," >&2
    echo "remove the old value from SUPublicEDKey first and run this script again." >&2
    exit 1
else
    echo "==> Writing the public key into $PLIST"
    /usr/libexec/PlistBuddy -c "Set :SUPublicEDKey $PUBLIC_KEY" "$PLIST"
fi

mkdir -p "$OUT"
chmod 700 "$OUT"
if [ ! -f "$BACKUP" ]; then
    scripts/sparkle-tool.sh generate_keys --account "$ACCOUNT" -x "$BACKUP" >/dev/null
    chmod 600 "$BACKUP"
fi

echo
echo "Done. Public key: $PUBLIC_KEY"
echo "The private key is in your keychain and backed up in $BACKUP"
echo
echo "Next:"
echo "  1. Commit the change to $PLIST (the public key is safe to share)."
echo "  2. Give the private key to GitHub, so releases built there are signed for updates."
echo "     On github.com/PatrikPavlin/Verbly: Settings > Secrets and variables > Actions >"
echo "     New repository secret, name SPARKLE_PRIVATE_KEY."
echo

if ! command -v pbcopy >/dev/null || [ ! -t 0 ]; then
    echo "     Secret: the text in $BACKUP"
    exit 0
fi

read -r -p "Press Return to copy the secret SPARKLE_PRIVATE_KEY to the clipboard. "
tr -d '\n' < "$BACKUP" | pbcopy
echo "Copied. Name: SPARKLE_PRIVATE_KEY, Secret: paste (Cmd+V). Then Add secret."
echo
read -r -p "Press Return to clear the clipboard. "
printf '' | pbcopy
echo "All set. The next release is signed for auto updates."
