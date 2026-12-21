#!/usr/bin/env bash
# Signs the update .zip and writes appcast.xml, the file Verbly's auto updater reads.
# scripts/build-release.sh runs it when the app has an update key (SUPublicEDKey).
#
#   scripts/make-appcast.sh build/DerivedData/Build/Products/Release/Verbly.app build/release/Verbly-0.2.0.zip
#
# The private key comes from SPARKLE_PRIVATE_KEY (the GitHub build sets it from the secret
# of that name) or else from your keychain (scripts/make-update-key.sh puts it there).
#
# appcast.xml is attached to every release. The app reads it from
# https://github.com/PatrikPavlin/Verbly/releases/latest/download/appcast.xml, which always
# points at the newest published release. When you press Publish release, the Appcast
# workflow copies your "What's new" text into it.
set -euo pipefail

cd "$(dirname "$0")/.."
APP="${1:?usage: scripts/make-appcast.sh <Verbly.app> <Verbly-x.y.z.zip>}"
ZIP="${2:?usage: scripts/make-appcast.sh <Verbly.app> <Verbly-x.y.z.zip>}"
OUT="$(dirname "$ZIP")/appcast.xml"
REPO_URL=https://github.com/PatrikPavlin/Verbly

plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Contents/Info.plist"; }
VERSION="$(plist CFBundleShortVersionString)"
BUILD="$(plist CFBundleVersion)"
MIN_MACOS="$(plist LSMinimumSystemVersion)"
PUBLIC_KEY="$(plist SUPublicEDKey 2>/dev/null || true)"
if [ -z "$PUBLIC_KEY" ]; then
    echo "error: $APP has no SUPublicEDKey. Run scripts/make-update-key.sh once." >&2
    exit 1
fi

echo "==> Signing $(basename "$ZIP") for auto updates"
if [ -n "${SPARKLE_PRIVATE_KEY:-}" ]; then
    SIGNATURE="$(printf '%s' "$SPARKLE_PRIVATE_KEY" | scripts/sparkle-tool.sh sign_update --ed-key-file - -p "$ZIP")"
elif [ -n "${GITHUB_ACTIONS:-}" ]; then
    echo "error: the app has an update key, but the SPARKLE_PRIVATE_KEY secret is missing, so" >&2
    echo "       this release could not be installed as an update. See RELEASING.md > Auto updates." >&2
    exit 1
else
    SIGNATURE="$(scripts/sparkle-tool.sh sign_update --account verbly -p "$ZIP")" || {
        echo "error: no update key in your keychain. Run scripts/make-update-key.sh once," >&2
        echo "       or import the backup: scripts/make-update-key.sh finds ~/Verbly-signing/sparkle-private-key.txt" >&2
        exit 1
    }
fi

# The app installs an update only if this signature matches the public key built into it,
# so check it the same way here. A wrong key would otherwise only show up on users' Macs.
xcrun swift scripts/verify-update-signature.swift "$PUBLIC_KEY" "$SIGNATURE" "$ZIP"

LENGTH="$(stat -f %z "$ZIP")"
PUB_DATE="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"
TAG="v$VERSION"

cat > "$OUT" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Verbly</title>
    <link>$REPO_URL</link>
    <description>Verbly updates</description>
    <language>en</language>
    <item>
      <title>Verbly $VERSION</title>
      <pubDate>$PUB_DATE</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$MIN_MACOS</sparkle:minimumSystemVersion>
      <sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>
      <sparkle:fullReleaseNotesLink>$REPO_URL/releases/tag/$TAG</sparkle:fullReleaseNotesLink>
      <description><![CDATA[
<!-- release notes -->
<p>See what is new on <a href="$REPO_URL/releases/tag/$TAG">GitHub</a>.</p>
<!-- /release notes -->
]]></description>
      <enclosure url="$REPO_URL/releases/download/$TAG/$(basename "$ZIP")"
                 length="$LENGTH"
                 type="application/octet-stream"
                 sparkle:edSignature="$SIGNATURE"/>
    </item>
  </channel>
</rss>
XML
echo "==> Wrote $OUT (version $VERSION, build $BUILD)"
