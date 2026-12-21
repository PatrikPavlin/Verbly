#!/usr/bin/env bash
# Builds a release copy of Verbly and packs it for GitHub Releases.
#
#   scripts/build-release.sh
#
# Output in build/release/:
#   Verbly-<version>.dmg   for people (open it, drag Verbly to Applications)
#   Verbly-<version>.zip   the same app, for Homebrew and auto updates
#   SHA256SUMS.txt         checksums of both
#   appcast.xml            for auto updates (Sparkle), when the app has an update key:
#                          the zip's EdDSA signature, made by scripts/make-appcast.sh
#
# The app is signed with the free, self-signed certificate "Verbly Release Signing"
# (make it once with scripts/make-signing-certificate.sh), or "Murmur Release Signing",
# its name from before the app was renamed. The same certificate on every
# release lets macOS keep Verbly's permissions after an update. Without it the app is
# ad-hoc signed, and users grant the permissions again after each update.
# Either way it is not notarized (that needs the paid Apple Developer Program), so macOS asks
# each user to approve it once: System Settings > Privacy & Security > Open Anyway.
# See RELEASING.md.
#
# VERBLY_SIGN_IDENTITY=<name>  sign with another certificate
# VERBLY_REQUIRE_SIGNING=1     stop instead of falling back to ad-hoc (the GitHub build sets it)
#
# The version comes from MARKETING_VERSION in project.yml.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
BUILD="$ROOT/build"
DERIVED="$BUILD/DerivedData"
OUT="$BUILD/release"
APP="$DERIVED/Build/Products/Release/Verbly.app"

if ! command -v xcodegen >/dev/null; then
    echo "error: xcodegen not found. Install it with: brew install xcodegen" >&2
    exit 1
fi

# xcodebuild needs the full Xcode app. Many Macs have the Command Line Tools selected
# instead (xcode-select), so then use Xcode from /Applications, for this script only.
if ! xcodebuild -version >/dev/null 2>&1; then
    if [ -d /Applications/Xcode.app ]; then
        xcode_app=/Applications/Xcode.app
    else
        xcode_app="$(find /Applications -maxdepth 1 -name 'Xcode*.app' | sort | tail -n 1)"
    fi
    if [ -n "$xcode_app" ] && DEVELOPER_DIR="$xcode_app/Contents/Developer" xcodebuild -version >/dev/null 2>&1; then
        export DEVELOPER_DIR="$xcode_app/Contents/Developer"
        echo "==> Using $xcode_app"
    else
        echo "error: xcodebuild cannot run. What it says:" >&2
        DEVELOPER_DIR="${xcode_app:+$xcode_app/Contents/Developer}" xcodebuild -version >&2 || true
        cat >&2 <<'EOF'

Fixes:
  - Xcode not installed: install it from the Mac App Store.
  - License not accepted:  sudo xcodebuild -license accept
  - First launch not done: open Xcode once, or run: xcodebuild -runFirstLaunch
  - Select Xcode for good: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
EOF
        exit 1
    fi
fi

# MLX (AI cleanup) compiles Metal shaders. Since Xcode 26 the Metal Toolchain is a
# separate download; get it once if it is missing.
if ! xcodebuild -showComponent MetalToolchain 2>/dev/null | grep -qi "status: installed"; then
    echo "==> Downloading the Metal Toolchain (one time, about 700 MB)"
    xcodebuild -downloadComponent MetalToolchain
fi

echo "==> Generating Verbly.xcodeproj"
xcodegen generate --quiet

echo "==> Building Verbly (Release, Apple Silicon). The first build takes a few minutes."
rm -rf "$OUT" "$APP"
mkdir -p "$OUT"
# CODE_SIGNING_ALLOWED=NO: no signing team needed here; the app is signed below.
xcodebuild \
    -project Verbly.xcodeproj \
    -scheme Verbly \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "$DERIVED" \
    -skipPackagePluginValidation \
    -skipMacroValidation \
    -quiet \
    ARCHS=arm64 \
    CODE_SIGNING_ALLOWED=NO \
    build

if [ ! -d "$APP" ]; then
    echo "error: build finished but $APP is missing" >&2
    exit 1
fi

# Before the rename the certificate was "Murmur Release Signing". It still works: keep using
# the certificate you have, since a new one makes every user grant the permissions again.
if [ -n "${VERBLY_SIGN_IDENTITY:-}" ]; then
    CANDIDATES=("$VERBLY_SIGN_IDENTITY")
else
    CANDIDATES=("Verbly Release Signing" "Murmur Release Signing")
fi
IDENTITY="${CANDIDATES[0]}"
for name in "${CANDIDATES[@]}"; do
    if security find-certificate -c "$name" >/dev/null 2>&1; then
        IDENTITY="$name"
        break
    fi
done
if security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then
    SIGN="$IDENTITY"
    echo "==> Signing with \"$IDENTITY\" (users keep their permissions after updating)"
elif [ -n "${VERBLY_REQUIRE_SIGNING:-}" ]; then
    echo "error: the certificate \"$IDENTITY\" is not in the keychain. See RELEASING.md." >&2
    exit 1
else
    SIGN="-"
    echo "==> Signing (ad-hoc)"
    echo "warning: no \"$IDENTITY\" certificate, so users lose Verbly's permissions when they" >&2
    echo "         update to this build. Run scripts/make-signing-certificate.sh once to fix that." >&2
fi

# Sign from the inside out: the helpers inside Sparkle.framework (the auto updater), then
# the embedded frameworks, then the app with its entitlements. Every piece gets the same
# signature: Sparkle's installer only runs when it is signed like the app.
# No hardened runtime: it is only needed for notarization (the paid path), and without a
# Team ID its library validation can stop embedded frameworks from loading.
sign() { codesign --force --sign "$SIGN" --timestamp=none "$@"; }
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
if [ -d "$SPARKLE" ]; then
    SPARKLE_B="$SPARKLE/Versions/B"
    # Downloader.xpc has entitlements of its own (network access), so they are kept.
    for helper in XPCServices/Installer.xpc XPCServices/Downloader.xpc Autoupdate Updater.app; do
        if [ -e "$SPARKLE_B/$helper" ]; then
            sign --preserve-metadata=entitlements "$SPARKLE_B/$helper"
        fi
    done
fi
if [ -d "$APP/Contents/Frameworks" ]; then
    find "$APP/Contents/Frameworks" -mindepth 1 -maxdepth 1 \( -name "*.framework" -o -name "*.dylib" \) -print0 |
        while IFS= read -r -d '' item; do
            sign "$item"
        done
fi
sign --entitlements Verbly/Verbly.entitlements "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
# What macOS checks to recognise Verbly after an update. With the certificate it names the
# bundle ID and the certificate, so it is the same for every release; ad-hoc it is a hash
# of this one build.
codesign --display --requirements - "$APP" 2>&1 | grep designated || true

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")"
NAME="Verbly-$VERSION"

echo "==> Packing $NAME.zip"
ditto -c -k --keepParent "$APP" "$OUT/$NAME.zip"

echo "==> Packing $NAME.dmg"
STAGE="$BUILD/dmg"
rm -rf "$STAGE"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/Verbly.app"
ln -s /Applications "$STAGE/Applications" # so people can drag Verbly onto it
# hdiutil sometimes fails with "Resource busy" on build machines, so try a few times.
for attempt in 1 2 3; do
    if hdiutil create -volname "Verbly" -srcfolder "$STAGE" -ov -format UDZO "$OUT/$NAME.dmg" >/dev/null; then
        break
    fi
    if [ "$attempt" = 3 ]; then
        echo "error: hdiutil could not create the disk image" >&2
        exit 1
    fi
    echo "hdiutil failed, trying again in 5 seconds"
    sleep 5
done
rm -rf "$STAGE"

echo "==> Checksums"
(cd "$OUT" && shasum -a 256 "$NAME.dmg" "$NAME.zip" | tee SHA256SUMS.txt)

# Auto updates: sign the zip and write appcast.xml. Only for an app with an update key
# (scripts/make-update-key.sh); without one, the app cannot update itself anyway.
UPDATE_KEY="$(/usr/libexec/PlistBuddy -c "Print :SUPublicEDKey" "$APP/Contents/Info.plist" 2>/dev/null || true)"
if [ -n "$UPDATE_KEY" ]; then
    scripts/make-appcast.sh "$APP" "$OUT/$NAME.zip"
else
    echo "warning: no update key (SUPublicEDKey) in Verbly/Info.plist, so this release cannot" >&2
    echo "         auto update itself and gets no appcast.xml. Run scripts/make-update-key.sh once." >&2
fi

echo
echo "Done: $OUT"
ls -lh "$OUT"
