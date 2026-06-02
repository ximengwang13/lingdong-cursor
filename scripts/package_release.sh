#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:-${VERSION:-1.0.0}}"
APP_DISPLAY_NAME="Mac Mouse Optimizer"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mac-mouse-release.XXXXXX")"
APP_PATH="$WORK_DIR/$APP_DISPLAY_NAME.app"
DMG_NAME="Mac-Mouse-Optimizer-v$VERSION.dmg"
ZIP_NAME="Mac-Mouse-Optimizer-v$VERSION.zip"

cleanup() {
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

cd "$ROOT_DIR"
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"

APP_DIR="$APP_PATH" VERSION="$VERSION" BUILD_NUMBER="${BUILD_NUMBER:-1}" "$ROOT_DIR/scripts/build_app.sh"

codesign --verify --deep --strict "$APP_PATH"

ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$DIST_DIR/$ZIP_NAME"

mkdir -p "$WORK_DIR/dmg"
ditto --noextattr --noqtn "$APP_PATH" "$WORK_DIR/dmg/$APP_DISPLAY_NAME.app"
ln -s /Applications "$WORK_DIR/dmg/Applications"
hdiutil create \
  -volname "$APP_DISPLAY_NAME" \
  -srcfolder "$WORK_DIR/dmg" \
  -ov \
  -format UDZO \
  "$DIST_DIR/$DMG_NAME" >/dev/null

(
  cd "$DIST_DIR"
  shasum -a 256 "$DMG_NAME" "$ZIP_NAME" > SHA256SUMS.txt
)

cat > "$DIST_DIR/RELEASE_NOTES.md" <<EOF
# Mac Mouse Optimizer $VERSION

下载给普通用户的文件：

- 推荐下载：\`$DMG_NAME\`
- 备用下载：\`$ZIP_NAME\`

第一次打开时，如果 macOS 提示无法验证开发者，请在 Finder 里右键点击应用，选择「打开」。授权辅助功能和输入监控后，退出并重新打开应用。

校验文件完整性可使用 \`SHA256SUMS.txt\`。
EOF

echo "$DIST_DIR/$DMG_NAME"
echo "$DIST_DIR/$ZIP_NAME"
