#!/usr/bin/env bash
#
# Build MattePaper (Release) and package it into a distributable .dmg.
#
# Usage:
#   scripts/make-dmg.sh [output-dir]
#
# Produces:  <output-dir>/MattePaper-<version>.dmg   (default output-dir: ./dist)
#
# The build is ad-hoc signed only (the project ships with CODE_SIGN_IDENTITY = "-"),
# so the resulting app is NOT notarized. First-launch instructions for users are in
# README.md ("Installing"). Runs locally and in CI (no signing certificates needed).

set -euo pipefail

SCHEME="MattePaper"
CONFIGURATION="Release"
OUTPUT_DIR="${1:-dist}"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

BUILD_DIR="$(mktemp -d)"
trap 'rm -rf "$BUILD_DIR"' EXIT

echo "==> Building $SCHEME ($CONFIGURATION)…"
xcodebuild \
  -project "MattePaper.xcodeproj" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -derivedDataPath "$BUILD_DIR/DerivedData" \
  CODE_SIGNING_ALLOWED=NO \
  build

APP_PATH="$(find "$BUILD_DIR/DerivedData/Build/Products/$CONFIGURATION" -maxdepth 1 -name '*.app' -print -quit)"
if [[ -z "${APP_PATH:-}" || ! -d "$APP_PATH" ]]; then
  echo "error: built .app not found under DerivedData" >&2
  exit 1
fi
echo "==> Built app: $APP_PATH"

# Read the marketing version straight from the built app so the .dmg name always
# matches what shipped.
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist")"
echo "==> Version: $VERSION"

# Stage the app next to an /Applications symlink so the .dmg shows the familiar
# drag-to-install layout.
STAGE_DIR="$BUILD_DIR/stage"
mkdir -p "$STAGE_DIR"
cp -R "$APP_PATH" "$STAGE_DIR/"
ln -s /Applications "$STAGE_DIR/Applications"

mkdir -p "$OUTPUT_DIR"
DMG_PATH="$OUTPUT_DIR/MattePaper-$VERSION.dmg"
rm -f "$DMG_PATH"

echo "==> Creating ${DMG_PATH}…"
hdiutil create \
  -volname "MattePaper $VERSION" \
  -srcfolder "$STAGE_DIR" \
  -fs HFS+ \
  -format UDZO \
  -ov \
  "$DMG_PATH"

echo "==> Done: $DMG_PATH"
