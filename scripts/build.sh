#!/bin/bash
# Build a local copy of Looksee. Run this on a Mac with Xcode installed.
set -euo pipefail

cd "$(dirname "$0")/.."

CONFIGURATION="${1:-Release}"
DERIVED_DATA="${DERIVED_DATA:-build}"

xcodebuild \
  -project Looksee.xcodeproj \
  -scheme Looksee \
  -configuration "$CONFIGURATION" \
  -derivedDataPath "$DERIVED_DATA" \
  CODE_SIGN_IDENTITY="-" \
  build

echo
echo "Built: $DERIVED_DATA/Build/Products/$CONFIGURATION/Looksee.app"
echo "Run:   open \"$DERIVED_DATA/Build/Products/$CONFIGURATION/Looksee.app\""
