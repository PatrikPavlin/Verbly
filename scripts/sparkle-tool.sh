#!/usr/bin/env bash
# Runs one of Sparkle's command line tools (generate_keys, sign_update, generate_appcast).
#
#   scripts/sparkle-tool.sh sign_update --help
#
# Uses the copy that Xcode downloaded with the Sparkle package (in build/DerivedData after
# scripts/build-release.sh), or else downloads Sparkle's release once into build/sparkle-tools.
set -euo pipefail

cd "$(dirname "$0")/.."
TOOL="${1:?usage: scripts/sparkle-tool.sh <generate_keys|sign_update|generate_appcast> [arguments]}"
shift

# The version to download when Xcode has not downloaded Sparkle yet. Any 2.x works for these tools.
SPARKLE_VERSION=2.11.0
CACHE="build/sparkle-tools/$SPARKLE_VERSION"

path=""
if [ -d build/DerivedData/SourcePackages/artifacts ]; then
    path="$(find build/DerivedData/SourcePackages/artifacts -type f -path "*/bin/$TOOL" 2>/dev/null | head -n 1)"
fi
if [ -z "$path" ]; then
    path="$CACHE/bin/$TOOL"
    if [ ! -x "$path" ]; then
        echo "==> Downloading Sparkle $SPARKLE_VERSION's tools (one time)" >&2
        mkdir -p "$CACHE"
        curl -fsSL "https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz" |
            tar -xJ -C "$CACHE" ./bin
    fi
fi
if [ ! -x "$path" ]; then
    echo "error: Sparkle's $TOOL not found" >&2
    exit 1
fi
exec "$path" "$@"
