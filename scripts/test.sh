#!/bin/bash
# Compile and run Looksee smoke checks against the app sources.
# Usage: ./scripts/test.sh [--snapshots <directory>]
set -euo pipefail

cd "$(dirname "$0")/.."

BUILD_DIR="${BUILD_DIR:-build/tests}"
mkdir -p "$BUILD_DIR"

SOURCES=()
while IFS= read -r file; do
  SOURCES+=("$file")
done < <(find Looksee -name '*.swift' ! -path '*/App/LookseeMain.swift' | sort)

ARCH="$(uname -m)"
xcrun swiftc \
  -target "${ARCH}-apple-macos14.0" \
  -o "${BUILD_DIR}/looksee-checks" \
  "${SOURCES[@]}" \
  Tests/main.swift

"${BUILD_DIR}/looksee-checks" "$@"
