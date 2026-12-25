#!/usr/bin/env bash
# Clash Sing macOS 一键构建与 DMG 打包脚本（对标 scripts/build_windows.ps1）。
#
# 用法：
#   ./scripts/build_macos.sh                          # 默认构建当前宿主架构（Apple Silicon 为 arm64）
#   ./scripts/build_macos.sh --arch arm64             # 仅打包 Apple Silicon (arm64)
#   ./scripts/build_macos.sh --arch x86_64            # 仅打包 Intel (x86_64，产物后缀 x64)
#   ./scripts/build_macos.sh --arch universal         # 打包通用双架构 (arm64 + x86_64)
#   ./scripts/build_macos.sh --skip-build             # 跳过 flutter build，直接打包现有 Release 产物
#
# 可选正式分发签名与公证环境变量（配置后自动执行）：
#   MACOS_SIGN_IDENTITY="Developer ID Application: <Team Name> (<TeamID>)"
#   APPLE_NOTARY_PROFILE="<xcrun notarytool store-credentials 配置名>"
#
# 产物：
#   build/installer/ClashSing-macOS-<version>-<arm64|x64|universal>.dmg

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

HOST_ARCH="$(uname -m)"
ARCH="$HOST_ARCH"
SKIP_BUILD=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --arch)
      ARCH="${2:-}"
      shift 2
      ;;
    --skip-build)
      SKIP_BUILD=1
      shift
      ;;
    -h|--help)
      sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "未知参数：$1（使用 --help 查看用法）" >&2
      exit 1
      ;;
  esac
done

case "$ARCH" in
  arm64)
    ARTIFACT_ARCH="arm64"
    EXCLUDED_ARCH="x86_64"
    ;;
  x86_64|x64)
    ARCH="x86_64"
    ARTIFACT_ARCH="x64"
    EXCLUDED_ARCH="arm64"
    ;;
  universal)
    ARTIFACT_ARCH="universal"
    EXCLUDED_ARCH=""
    ;;
  *)
    echo "不支持的架构：$ARCH（可选：arm64 / x86_64 / universal）" >&2
    exit 1
    ;;
esac

if [[ ! -f pubspec.yaml ]]; then
  echo "未找到 pubspec.yaml，请在仓库根目录执行。" >&2
  exit 1
fi

RAW_VERSION="$(grep -m1 '^version:' pubspec.yaml | sed 's/^version:[[:space:]]*//' | tr -d '\r')"
APP_VERSION="${RAW_VERSION%%+*}"
if [[ -z "$APP_VERSION" ]]; then
  echo "未能从 pubspec.yaml 解析 version 字段。" >&2
  exit 1
fi

APP_NAME="Clash Sing"
APP_BUNDLE="build/macos/Build/Products/Release/${APP_NAME}.app"
OVERRIDE_XCCONFIG="macos/Runner/Configs/BuildOverrides.local.xcconfig"
STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/clash_sing_dmg.XXXXXX")"

cleanup() {
  rm -rf "$STAGING_DIR"
  rm -f "$OVERRIDE_XCCONFIG"
}
trap cleanup EXIT

# 1. Flutter build macos (release)
if [[ "$SKIP_BUILD" -eq 0 ]]; then
  echo "== Flutter build macos --release (arch=${ARCH}) =="
  if ! command -v flutter >/dev/null 2>&1; then
    echo "未找到 flutter，请确认 Flutter SDK 已加入 PATH。" >&2
    exit 1
  fi

  if [[ "$ARCH" != "universal" ]]; then
    cat > "$OVERRIDE_XCCONFIG" <<EOF
// Generated temporarily by scripts/build_macos.sh (auto-cleaned on exit)
ARCHS = ${ARCH}
EXCLUDED_ARCHS = ${EXCLUDED_ARCH}
ONLY_ACTIVE_ARCH = NO
EOF
  else
    rm -f "$OVERRIDE_XCCONFIG"
  fi

  flutter build macos --release
  rm -f "$OVERRIDE_XCCONFIG"
fi

if [[ ! -d "$APP_BUNDLE" ]]; then
  echo "未找到构建产物：${APP_BUNDLE}" >&2
  exit 1
fi

# 2. 可选 Developer ID 正式重签（未设置 MACOS_SIGN_IDENTITY 时保留 Xcode 原生签名）
if [[ -n "${MACOS_SIGN_IDENTITY:-}" ]]; then
  echo "== Developer ID 重签（${MACOS_SIGN_IDENTITY}）=="
  # 从内向外签名：Frameworks → PacketTunnel.appex → 主 App
  if [[ -d "${APP_BUNDLE}/Contents/Frameworks" ]]; then
    find "${APP_BUNDLE}/Contents/Frameworks" -maxdepth 1 \( -name '*.framework' -o -name '*.dylib' \) -print0 | while IFS= read -r -d '' fw; do
      codesign --force --options runtime --timestamp --sign "$MACOS_SIGN_IDENTITY" "$fw"
    done
  fi
  codesign --force --options runtime --timestamp \
    --entitlements macos/PacketTunnel/PacketTunnel.entitlements \
    --sign "$MACOS_SIGN_IDENTITY" \
    "${APP_BUNDLE}/Contents/PlugIns/PacketTunnel.appex"
  codesign --force --options runtime --timestamp \
    --entitlements macos/Runner/Release.entitlements \
    --sign "$MACOS_SIGN_IDENTITY" \
    "$APP_BUNDLE"
  codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
fi

# 3. 打包压缩 DMG
echo "== 打包 DMG（version=${APP_VERSION}, arch=${ARTIFACT_ARCH}）=="
OUT_DIR="build/installer"
mkdir -p "$OUT_DIR"
DMG_PATH="${OUT_DIR}/ClashSing-macOS-${APP_VERSION}-${ARTIFACT_ARCH}.dmg"
rm -f "$DMG_PATH"

cp -R "$APP_BUNDLE" "${STAGING_DIR}/${APP_NAME}.app"
ln -s /Applications "${STAGING_DIR}/Applications"

hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null

# 4. 可选 Apple 公证与装订（需提前通过 xcrun notarytool store-credentials 配置 profile）
if [[ -n "${APPLE_NOTARY_PROFILE:-}" ]]; then
  echo "== Apple Notarization（profile=${APPLE_NOTARY_PROFILE}）=="
  xcrun notarytool submit "$DMG_PATH" \
    --keychain-profile "$APPLE_NOTARY_PROFILE" \
    --wait
  xcrun stapler staple "$DMG_PATH"
fi

# 5. 报告产物体积与校验和
APP_SIZE_MB="$(du -sm "$APP_BUNDLE" | awk '{print $1}')"
DMG_SIZE_MB="$(awk -v b="$(stat -f%z "$DMG_PATH")" 'BEGIN { printf "%.2f", b / 1048576 }')"
DMG_SHA256="$(shasum -a 256 "$DMG_PATH" | awk '{print $1}')"

echo ""
echo "== 完成 =="
echo "  App 产物: ${APP_BUNDLE} (${APP_SIZE_MB} MB)"
echo "  DMG 产物: ${DMG_PATH} (${DMG_SIZE_MB} MB)"
echo "  SHA256:   ${DMG_SHA256}"
