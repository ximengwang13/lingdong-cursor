#!/usr/bin/env bash
set -euo pipefail

APP_NAME="MacMouseOptimizer"
BUNDLE_NAME="灵动光标"
BUNDLE_ID="${BUNDLE_ID:-com.github.macmouseoptimizer.app}"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
UNIVERSAL="${UNIVERSAL:-0}"
DEFAULT_LOCAL_SIGN_IDENTITY="Lingdong Cursor Local Code Signing"
DEFAULT_LOCAL_SIGN_KEYCHAIN="$HOME/Library/Keychains/lingdong-cursor-dev-signing.keychain-db"
CODE_SIGN_IDENTITY="${CODE_SIGN_IDENTITY:-}"
CODE_SIGN_KEYCHAIN="${CODE_SIGN_KEYCHAIN:-}"
CODE_SIGN_KEYCHAIN_PASSWORD="${CODE_SIGN_KEYCHAIN_PASSWORD:-lingdong-cursor-dev}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RELEASE_DIR="$ROOT_DIR/.build/release"
APP_DIR="${APP_DIR:-$ROOT_DIR/.build/$BUNDLE_NAME.app}"
STAGING_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/mac-mouse-optimizer.XXXXXX")"
STAGED_APP="$STAGING_ROOT/$BUNDLE_NAME.app"
ICON_FILE="$ROOT_DIR/Resources/AppIcon.icns"
BUILT_IN_SKINS_DIR="$ROOT_DIR/Resources/BuiltInCursorSkins"

cleanup() {
  rm -rf "$STAGING_ROOT"
}
trap cleanup EXIT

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

if [[ -d "$BUILT_IN_SKINS_DIR" ]]; then
  mkdir -p "$STAGED_APP/Contents/Resources"
  ditto --noextattr --noqtn "$BUILT_IN_SKINS_DIR" "$STAGED_APP/Contents/Resources/BuiltInCursorSkins"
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

add_keychain_to_search_list() {
  local keychain="$1"
  local current_keychains=()
  local existing

  while IFS= read -r existing; do
    existing="${existing#\"}"
    existing="${existing%\"}"
    [[ -n "$existing" ]] && current_keychains+=("$existing")
  done < <(security list-keychains -d user | sed 's/^[[:space:]]*"//; s/"$//')

  for existing in "${current_keychains[@]}"; do
    if [[ "$existing" == "$keychain" ]]; then
      return
    fi
  done

  security list-keychains -d user -s "$keychain" "${current_keychains[@]}"
}

find_signing_identity_hash() {
  local keychain="$1"
  local identity_name="$2"

  security find-identity -v -p codesigning "$keychain" 2>/dev/null |
    awk -v quoted_name="\"$identity_name\"" 'index($0, quoted_name) { print $2; exit }'
}

resolve_signing_identity() {
  if [[ -n "$CODE_SIGN_IDENTITY" ]]; then
    return
  fi

  if [[ -f "$DEFAULT_LOCAL_SIGN_KEYCHAIN" ]]; then
    local identity_hash
    identity_hash="$(find_signing_identity_hash "$DEFAULT_LOCAL_SIGN_KEYCHAIN" "$DEFAULT_LOCAL_SIGN_IDENTITY")"

    if [[ -n "$identity_hash" ]]; then
      CODE_SIGN_IDENTITY="$identity_hash"
      CODE_SIGN_KEYCHAIN="${CODE_SIGN_KEYCHAIN:-$DEFAULT_LOCAL_SIGN_KEYCHAIN}"
    fi
  fi
}

prepare_signing_keychain() {
  if [[ -n "$CODE_SIGN_KEYCHAIN" ]]; then
    security unlock-keychain -p "$CODE_SIGN_KEYCHAIN_PASSWORD" "$CODE_SIGN_KEYCHAIN" 2>/dev/null || true
    add_keychain_to_search_list "$CODE_SIGN_KEYCHAIN"
  elif [[ -f "$DEFAULT_LOCAL_SIGN_KEYCHAIN" ]]; then
    CODE_SIGN_KEYCHAIN="${CODE_SIGN_KEYCHAIN:-$DEFAULT_LOCAL_SIGN_KEYCHAIN}"
    security unlock-keychain -p "$CODE_SIGN_KEYCHAIN_PASSWORD" "$CODE_SIGN_KEYCHAIN" 2>/dev/null || true
    add_keychain_to_search_list "$CODE_SIGN_KEYCHAIN"
  fi
}

codesign_app() {
  resolve_signing_identity

  if [[ -n "$CODE_SIGN_IDENTITY" ]]; then
    prepare_signing_keychain
    local sign_args=(--force --deep --sign "$CODE_SIGN_IDENTITY")
    codesign "${sign_args[@]}" "$STAGED_APP" >/dev/null
  else
    echo "warning: no stable code signing identity found; falling back to ad-hoc signing." >&2
    echo "warning: run scripts/setup_local_signing.sh once to keep macOS privacy permissions across rebuilds." >&2
    codesign --force --deep --sign - "$STAGED_APP" >/dev/null
  fi
}

xattr -cr "$STAGED_APP" 2>/dev/null || true
codesign_app
codesign --verify --deep --strict "$STAGED_APP"
ditto --noextattr --noqtn "$STAGED_APP" "$APP_DIR"
codesign --verify --deep "$APP_DIR"
echo "$APP_DIR"
