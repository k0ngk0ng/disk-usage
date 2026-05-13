#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_NAME="${APP_NAME:-Disk Usage}"
DMG_BASENAME="${DMG_BASENAME:-DiskUsage}"
VOL_NAME="${VOL_NAME:-Disk Usage}"

if [ -z "${VERSION:-}" ]; then
  VERSION="$(git -C "$ROOT_DIR" describe --tags --always --dirty 2>/dev/null || echo dev)"
fi
VERSION="${VERSION//\//-}"

if [ -z "${APP_VERSION:-}" ]; then
  version_without_v="${VERSION#v}"
  if [[ "$version_without_v" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
    export APP_VERSION="$version_without_v"
  fi
fi

export APP_NAME
export APP_VERSION="${APP_VERSION:-0.1.0}"
export BUILD_NUMBER="${BUILD_NUMBER:-1}"

APP_DIR="$BUILD_DIR/${APP_NAME}.app"
DMG_PATH="${DMG_PATH:-$BUILD_DIR/${DMG_BASENAME}-${VERSION}.dmg}"
mkdir -p "$BUILD_DIR"
STAGING_DIR="$(mktemp -d "$BUILD_DIR/dmg.XXXXXX")"

cleanup() {
  rm -rf "$STAGING_DIR"
}
trap cleanup EXIT

"$ROOT_DIR/scripts/build_app.sh" >/dev/null

cp -R "$APP_DIR" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"

rm -f "$DMG_PATH"
hdiutil create \
  -volname "$VOL_NAME" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  -imagekey zlib-level=9 \
  "$DMG_PATH" >/dev/null

hdiutil verify "$DMG_PATH" >/dev/null

echo "$DMG_PATH"
