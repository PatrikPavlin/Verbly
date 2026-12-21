#!/usr/bin/env bash
# Writes the Homebrew cask for one Verbly release, with its version and checksum.
#
#   scripts/update-homebrew-cask.sh 0.2.0                       checksum of the release's .zip on GitHub
#   scripts/update-homebrew-cask.sh 0.2.0 build/release/Verbly-0.2.0.zip   checksum of a local .zip
#
# Prints the cask, or writes it to $CASK_OUT when that is set, for example
#   CASK_OUT=../homebrew-tap/Casks/verbly.rb scripts/update-homebrew-cask.sh 0.2.0
#
# The local .zip must be the exact file attached to the release, or installs fail with a
# checksum error. The template is homebrew/verbly.rb. See RELEASING.md > Homebrew.
set -euo pipefail

cd "$(dirname "$0")/.."

version="${1:-}"
version="${version#v}"
if [ -z "$version" ]; then
    echo "usage: scripts/update-homebrew-cask.sh <version> [path to Verbly-<version>.zip]" >&2
    exit 1
fi
zip="${2:-}"

if [ -z "$zip" ]; then
    url="https://github.com/PatrikPavlin/Verbly/releases/download/v$version/Verbly-$version.zip"
    zip="$(mktemp -t verbly-zip.XXXXXX)"
    trap 'rm -f "$zip"' EXIT
    echo "==> Downloading $url" >&2
    if ! curl -fsSL --retry 3 -o "$zip" "$url"; then
        echo "error: could not download $url. Is the release published, and is the repository public?" >&2
        exit 1
    fi
fi

if command -v shasum >/dev/null; then
    sha="$(shasum -a 256 "$zip" | awk '{print $1}')"
else
    sha="$(sha256sum "$zip" | awk '{print $1}')"
fi

cask="$(sed -e "s/@VERSION@/$version/" -e "s/@SHA256@/$sha/" homebrew/verbly.rb \
    | sed -e '/^# Homebrew cask for Verbly/,/^# this file/d')"
cask="# Written by scripts/update-homebrew-cask.sh in PatrikPavlin/Verbly. Do not edit by hand.
$cask"

if [ -n "${CASK_OUT:-}" ]; then
    mkdir -p "$(dirname "$CASK_OUT")"
    printf '%s\n' "$cask" > "$CASK_OUT"
    echo "==> Wrote $CASK_OUT (version $version, sha256 $sha)" >&2
else
    printf '%s\n' "$cask"
fi
