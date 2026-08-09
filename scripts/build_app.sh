#!/usr/bin/env bash
set -euo pipefail

APP_NAME="MacMouseOptimizer"
BUNDLE_NAME="灵动光标"
BUNDLE_ID="${BUNDLE_ID:-com.github.macmouseoptimizer.app}"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
UNIVERSAL="${UNIVERSAL:-0}"
CODE_SIGN_IDENTITY="${CODE_SIGN_IDENTITY:-}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RELEASE_DIR="$ROOT_DIR/.build/release"
APP_DIR="${APP_DIR:-$ROOT_DIR/.build/$BUNDLE_NAME.app}"
STAGING_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/mac-mouse-optimizer.XXXXXX")"
STAGED_APP="$STAGING_ROOT/$BUNDLE_NAME.app"
ICON_FILE="$ROOT_DIR/Resources/AppIcon.icns"
ICONSET_DIR="$ROOT_DIR/Resources/AppIcon.iconset"

cleanup() {
  rm -rf "$STAGING_ROOT"
}
trap cleanup EXIT

if [[ ! -f "$ICON_FILE" && -d "$ICONSET_DIR" ]]; then
  ICON_FILE="$STAGING_ROOT/AppIcon.icns"
  iconutil -c icns "$ICONSET_DIR" -o "$ICON_FILE"
fi

SIGNING_IDENTITY="${CODE_SIGN_IDENTITY:--}"
if [[ "$SIGNING_IDENTITY" == "-" ]]; then
  echo "warning: using ad-hoc code signing. macOS privacy permissions may need to be re-added after rebuilds." >&2
  echo "warning: set CODE_SIGN_IDENTITY to an existing trusted identity for stable TCC permissions." >&2
else
  echo "Signing with identity: $SIGNING_IDENTITY" >&2
fi

cd "$ROOT_DIR"
if [[ "$UNIVERSAL" == "1" ]]; then
  swift build -c release --arch arm64 --arch x86_64
  BINARY_PATH=""
  while IFS= read -r candidate; do
    if lipo -info "$candidate" 2>/dev/null | grep -q "arm64" && lipo -info "$candidate" 2>/dev/null | grep -q "x86_64"; then
      BINARY_PATH="$candidate"
      break
    fi
  done < <(find "$ROOT_DIR/.build" -type f -name "$APP_NAME" -perm -111 | sort)

  if [[ -z "$BINARY_PATH" ]]; then
    echo "error: universal binary was not found. Run without UNIVERSAL=1 or install full Xcode." >&2
    exit 1
  fi
else
  swift build -c release
  BINARY_PATH="$RELEASE_DIR/$APP_NAME"
fi

rm -rf "$APP_DIR" "$STAGED_APP"
mkdir -p "$STAGED_APP/Contents/MacOS"
cp "$BINARY_PATH" "$STAGED_APP/Contents/MacOS/$APP_NAME"

if [[ -f "$ICON_FILE" ]]; then
  mkdir -p "$STAGED_APP/Contents/Resources"
  cp "$ICON_FILE" "$STAGED_APP/Contents/Resources/AppIcon.icns"
fi

if [[ -d "$ROOT_DIR/Resources/BuiltInCursorSkins" ]]; then
  mkdir -p "$STAGED_APP/Contents/Resources"
  ditto --noextattr --noqtn "$ROOT_DIR/Resources/BuiltInCursorSkins" "$STAGED_APP/Contents/Resources/BuiltInCursorSkins"
fi

/usr/libexec/PlistBuddy -c "Clear dict" "$STAGED_APP/Contents/Info.plist" >/dev/null 2>&1 || true
/usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string $APP_NAME" "$STAGED_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string $BUNDLE_ID" "$STAGED_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleName string $BUNDLE_NAME" "$STAGED_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string $BUNDLE_NAME" "$STAGED_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundlePackageType string APPL" "$STAGED_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $VERSION" "$STAGED_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleVersion string $BUILD_NUMBER" "$STAGED_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :LSMinimumSystemVersion string 13.0" "$STAGED_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :NSHighResolutionCapable bool true" "$STAGED_APP/Contents/Info.plist"
if [[ -f "$ICON_FILE" ]]; then
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$STAGED_APP/Contents/Info.plist"
fi

xattr -cr "$STAGED_APP" 2>/dev/null || true
codesign --force --deep --sign "$SIGNING_IDENTITY" "$STAGED_APP" >/dev/null
codesign --verify --deep --strict "$STAGED_APP"
ditto --noextattr --noqtn "$STAGED_APP" "$APP_DIR"
codesign --verify --deep "$APP_DIR"
echo "$APP_DIR"
