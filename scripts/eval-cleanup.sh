#!/usr/bin/env bash
# Runs the AI cleanup test set (VerblyTests/CleanupEvalCases.swift) with the real model on
# this Mac and writes build/cleanup-eval.md. See TESTING.md.
#
#   scripts/eval-cleanup.sh          Fast (Gemma 3 1B)
#   scripts/eval-cleanup.sh better   Better (Llama 3.2 3B)
#   scripts/eval-cleanup.sh all      both, one after the other
#
# The model must have been downloaded once by Verbly (Settings > AI cleanup). Quit Verbly
# first on a Mac with 8 GB of memory, so two copies of the model are not loaded at once.
set -euo pipefail

cd "$(dirname "$0")/.."

case "${1:-fast}" in
  fast) MODEL=gemma3-1b ;;
  better) MODEL=llama3.2-3b ;;
  all) MODEL=all ;;
  *) echo "Usage: scripts/eval-cleanup.sh [fast|better|all]"; exit 1 ;;
esac

mkdir -p build
REPORT="$(pwd)/build/cleanup-eval.md"
LOG="$(pwd)/build/cleanup-eval.log"
rm -f "$REPORT"

# Always regenerate: a branch with new Swift files needs them in the project.
xcodegen generate --quiet

echo "Running the cleanup test set with $MODEL. The first run builds the app, which takes a few minutes."

# TEST_RUNNER_ variables reach the tests without the prefix. Same build folder as Xcode,
# so this reuses what Cmd+R already built.
TEST_RUNNER_VERBLY_EVAL="$MODEL" TEST_RUNNER_VERBLY_EVAL_REPORT="$REPORT" \
  xcodebuild test \
    -project Verbly.xcodeproj \
    -scheme Verbly \
    -destination 'platform=macOS,arch=arm64' \
    -only-testing:VerblyTests/CleanupEvalTests \
    -skipPackagePluginValidation \
    -skipMacroValidation \
    > "$LOG" 2>&1 || true

if [ -f "$REPORT" ]; then
  grep -E "^## " "$REPORT"
  grep -E "^### FAIL" "$REPORT" || true
  echo
  echo "Full report: $REPORT"
  open "$REPORT" 2>/dev/null || true
else
  grep -E "error:|failed|\*\* TEST" "$LOG" | tail -20 || true
  echo "No report was written. The whole log is in $LOG"
  exit 1
fi
