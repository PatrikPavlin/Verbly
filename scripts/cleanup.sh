#!/usr/bin/env bash
# Frees the disk space that building and trying Verbly leaves behind.
#
#   scripts/cleanup.sh                     show what can go, then ask before each group
#   scripts/cleanup.sh --dry-run           only show it, delete nothing
#   scripts/cleanup.sh --yes               delete without asking
#   scripts/cleanup.sh --metal-toolchain   also remove Xcode's Metal Toolchain (about 0.9 GB)
#   scripts/cleanup.sh --all-models        also delete the models Verbly uses now
#   scripts/cleanup.sh --xcode-caches      also clear DerivedData and the Swift package cache
#                                          of ALL your Xcode projects
#
# What it looks at (only things Verbly or Murmur made, unless you add the options above):
#   1. Build output: this repo's build/ folder, Xcode's DerivedData for Verbly and Murmur.
#   2. Speech models (Whisper) that are not picked in Verbly's Settings, in
#      ~/Library/Application Support/Verbly (and Murmur), plus the copies the very first
#      builds put in ~/Documents/huggingface.
#   3. AI cleanup models (MLX) that are not picked in Settings. In the shared Hugging Face
#      cache only Verbly's own two models are ever touched.
#
# Everything here comes back by itself when needed: Xcode rebuilds, Verbly downloads a model
# again if you pick it, and build-release.sh downloads the Metal Toolchain again.
# Settings > Storage > Delete Unused Models in the app does group 3 and most of group 2.
set -euo pipefail

cd "$(dirname "$0")/.."
REPO="$(pwd)"

DRY_RUN=0
ASSUME_YES=0
METAL=0
ALL_MODELS=0
XCODE_CACHES=0
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=1 ;;
        --yes|-y) ASSUME_YES=1 ;;
        --metal-toolchain) METAL=1 ;;
        --all-models) ALL_MODELS=1 ;;
        --xcode-caches) XCODE_CACHES=1 ;;
        -h|--help) sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "error: unknown option $arg (see --help)" >&2; exit 1 ;;
    esac
done

# Without a terminal to answer in, only show what would go.
if [ "$ASSUME_YES" = 0 ] && [ ! -t 0 ]; then
    DRY_RUN=1
fi

BUNDLE_ID="com.patrikpavlin.verbly"
SUPPORT="$HOME/Library/Application Support"
DERIVED="$HOME/Library/Developer/Xcode/DerivedData"
WHISPER_REPO="models/argmaxinc/whisperkit-coreml"
if [ -n "${HF_HUB_CACHE:-}" ]; then
    HUB="$HF_HUB_CACHE"
elif [ -n "${HF_HOME:-}" ]; then
    HUB="$HF_HOME/hub"
else
    HUB="$HOME/.cache/huggingface/hub"
fi
OLD_HF="$HOME/Documents/huggingface/models"

# The models picked in Settings (the app's defaults when nothing was picked yet).
SPEECH_MODEL="$(defaults read "$BUNDLE_ID" model 2>/dev/null || echo base.en)"
CLEANUP_MODEL="$(defaults read "$BUNDLE_ID" cleanupModel 2>/dev/null || echo gemma3-1b)"

# Verbly's AI cleanup models: settings ID and Hugging Face repo (CleanupModel in LLMCleaner.swift).
cleanup_repo() {
    case "$1" in
        gemma3-1b) echo "mlx-community/gemma-3-1b-it-qat-4bit" ;;
        llama3.2-3b) echo "mlx-community/Llama-3.2-3B-Instruct-4bit" ;;
    esac
}
CLEANUP_IDS="gemma3-1b llama3.2-3b"

TOTAL_FREED=0
TOTAL_FOUND=0

# Size in KB of the paths that exist.
size_kb() {
    local total=0 kb p
    for p in "$@"; do
        [ -e "$p" ] || continue
        kb="$(du -sk "$p" 2>/dev/null | awk '{print $1}')"
        total=$((total + ${kb:-0}))
    done
    echo "$total"
}

# The path with ~ for the home folder, shorter to read.
pretty() {
    case "$1" in
        "$HOME"/*) echo "~${1#"$HOME"}" ;;
        *) echo "$1" ;;
    esac
}

human() {
    awk -v kb="$1" 'BEGIN {
        if (kb >= 1048576) printf "%.1f GB", kb / 1048576
        else if (kb >= 1024) printf "%.0f MB", kb / 1024
        else printf "%d KB", kb
    }'
}

ask() {
    if [ "$DRY_RUN" = 1 ]; then return 1; fi
    if [ "$ASSUME_YES" = 1 ]; then return 0; fi
    local answer
    read -r -p "$1 [y/N] " answer
    case "$answer" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

# offer "Title" path...  Lists the paths that exist with their size and deletes them on yes.
offer() {
    local title="$1"; shift
    local existing=() p
    for p in "$@"; do
        [ -e "$p" ] && existing+=("$p")
    done
    echo
    echo "== $title"
    if [ "${#existing[@]}" = 0 ]; then
        echo "   nothing to delete"
        return
    fi
    local kb
    for p in "${existing[@]}"; do
        kb="$(size_kb "$p")"
        printf '   %8s  %s\n' "$(human "$kb")" "$(pretty "$p")"
    done
    kb="$(size_kb "${existing[@]}")"
    TOTAL_FOUND=$((TOTAL_FOUND + kb))
    if ask "   Delete these ($(human "$kb"))?"; then
        rm -rf "${existing[@]}"
        TOTAL_FREED=$((TOTAL_FREED + kb))
        echo "   deleted"
    elif [ "$DRY_RUN" = 1 ]; then
        echo "   (dry run: kept)"
    else
        echo "   kept"
    fi
}

echo "Verbly cleanup"
echo "Picked in Settings: speech model $SPEECH_MODEL, AI cleanup model $CLEANUP_MODEL"
[ "$DRY_RUN" = 1 ] && echo "Dry run: nothing is deleted."

# 1. Build output ---------------------------------------------------------------------------
build_paths=("$REPO/build")
for d in "$DERIVED"/Verbly-* "$DERIVED"/Murmur-*; do
    [ -e "$d" ] && build_paths+=("$d")
done
offer "Build output (Xcode makes it again on the next build)" "${build_paths[@]}"

# 2 and 3. Models -------------------------------------------------------------------------------
if pgrep -x Verbly >/dev/null 2>&1 || pgrep -x Murmur >/dev/null 2>&1; then
    echo
    echo "== Models: skipped, because Verbly (or Murmur) is running. Quit it from its menu bar icon"
    echo "   and run this script again, or use Settings > Storage > Delete Unused Models in the app."
else
    # Speech models: every Whisper folder except the picked one.
    speech_paths=()
    if [ "$ALL_MODELS" = 1 ]; then
        speech_paths+=("$SUPPORT/Verbly/Models" "$SUPPORT/Murmur/Models")
    else
        for base in "$SUPPORT/Verbly/Models" "$SUPPORT/Murmur/Models"; do
            repo_dir="$base/$WHISPER_REPO"
            [ -d "$repo_dir" ] || continue
            for d in "$repo_dir"/*/; do
                [ -d "$d" ] || continue
                d="${d%/}"
                name="$(basename "$d")"
                if [ "$name" = "$SPEECH_MODEL" ] || [[ "$name" == *"whisper-$SPEECH_MODEL" ]]; then
                    continue
                fi
                speech_paths+=("$d")
                notes="$repo_dir/.cache/huggingface/download/$name"
                [ -e "$notes" ] && speech_paths+=("$notes")
            done
        done
    fi
    # The first builds kept models in ~/Documents/huggingface (WhisperKit's default). Verbly
    # no longer reads them.
    speech_paths+=("$OLD_HF/argmaxinc/whisperkit-coreml")
    for d in "$OLD_HF"/openai/whisper-*; do
        [ -e "$d" ] && speech_paths+=("$d")
    done
    offer "Speech models not in use (Verbly downloads one again if you pick it)" "${speech_paths[@]}"

    # AI cleanup models: only Verbly's own repos.
    cleanup_paths=()
    for id in $CLEANUP_IDS; do
        repo="$(cleanup_repo "$id")"
        name="models--${repo//\//--}"
        if [ "$ALL_MODELS" = 1 ] || [ "$id" != "$CLEANUP_MODEL" ]; then
            cleanup_paths+=("$HUB/$name" "$HUB/.metadata/$name" "$HUB/.locks/$name")
        fi
        # Old copies from before Verbly used the shared cache.
        cleanup_paths+=("$OLD_HF/$repo")
    done
    offer "AI cleanup models not in use (Verbly downloads one again if you pick it)" "${cleanup_paths[@]}"
fi

# Optional: the caches of every Xcode project ---------------------------------------------------
if [ "$XCODE_CACHES" = 1 ]; then
    offer "Xcode caches of ALL projects (each project rebuilds, packages download again)" \
        "$DERIVED" "$HOME/Library/Caches/org.swift.swiftpm"
fi

# Optional: Metal Toolchain ---------------------------------------------------------------------
if [ "$METAL" = 1 ]; then
    echo
    echo "== Metal Toolchain (Xcode component, about 0.9 GB)"
    if ! command -v xcodebuild >/dev/null || ! xcodebuild -showComponent MetalToolchain >/dev/null 2>&1; then
        echo "   xcodebuild cannot check it. Remove it in Xcode > Settings > Components instead."
    elif ! xcodebuild -showComponent MetalToolchain 2>/dev/null | grep -qi "status: installed"; then
        echo "   not installed"
    else
        echo "   Building Verbly needs it. scripts/build-release.sh downloads it again, or run:"
        echo "   xcodebuild -downloadComponent MetalToolchain"
        if ask "   Remove the Metal Toolchain?"; then
            if xcodebuild -deleteComponent MetalToolchain; then
                echo "   removed"
            else
                echo "   xcodebuild could not remove it. Use Xcode > Settings > Components instead."
            fi
        elif [ "$DRY_RUN" = 1 ]; then
            echo "   (dry run: kept)"
        else
            echo "   kept"
        fi
    fi
fi

echo
if [ "$DRY_RUN" = 1 ]; then
    echo "Could free $(human "$TOTAL_FOUND"). Run without --dry-run to choose what to delete."
else
    echo "Freed $(human "$TOTAL_FREED")."
fi
