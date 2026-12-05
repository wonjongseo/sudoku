#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)/ios/Runner.xcodeproj"
out="$(mktemp -d "${TMPDIR:-/tmp}/sudoku-ios-products.XXXXXX")"
trap 'rm -rf "$out"' EXIT
for scheme in Runner SudokuClip SudokuMessages; do
  xcodebuild -project "$project" -scheme "$scheme" -configuration Debug -sdk iphoneos -destination generic/platform=iOS -derivedDataPath "$out/$scheme" CODE_SIGNING_ALLOWED=NO build
done
