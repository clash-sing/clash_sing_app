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
# 可选构建期签名与标识注入环境变量（用于 CI 或本地手动描述文件构建）：
#   MACOS_TEAM_ID="<10 位 Apple Developer Team ID>"
#   MACOS_BUNDLE_ID="<主 App 正式 Bundle ID，如 com.clashsing.app>"
#   MACOS_TUNNEL_BUNDLE_ID="<可选，隧道扩展 Bundle ID；留空默认 ${MACOS_BUNDLE_ID}.PacketTunnel>"
#   MACOS_CODE_SIGN_STYLE="<可选，Automatic 或 Manual；设置任一 *_PROFILE_SPECIFIER 时默认 Manual>"
#   MACOS_RUNNER_PROFILE_SPECIFIER="<主 App 描述文件 UUID 或名称>"
#   MACOS_TUNNEL_PROFILE_SPECIFIER="<隧道扩展描述文件 UUID 或名称>"
#   MACOS_SIGN_IDENTITY="Developer ID Application: <Team Name> (<TeamID>)"
#
# 可选 Apple 公证与装订环境变量（二选一，配置后自动执行）：
#   本地钥匙串方式：
#     APPLE_NOTARY_PROFILE="<xcrun notarytool store-credentials 配置名>"
#   CI App Store Connect API Key 方式：
#     APPLE_NOTARY_KEY_PATH="</path/to/AuthKey_XXX.p8>"
#     APPLE_NOTARY_KEY_ID="<API Key ID>"
#     APPLE_NOTARY_ISSUER_ID="<可选：组织账号 Team API Key 填 Issuer UUID；个人账号 Individual API Key 留空>"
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
      awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; next } NR>1 { exit }' "$0"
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
# STAGING_DIR 仅放将打入 DMG 卷根的内容；SIGN_TMP_DIR 放 entitlements/公证 JSON 等临时文件，避免混入 DMG
STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/clash_sing_dmg.XXXXXX")"
SIGN_TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/clash_sing_sign.XXXXXX")"

cleanup() {
  rm -rf "$STAGING_DIR" "$SIGN_TMP_DIR"
  rm -f "$OVERRIDE_XCCONFIG"
}
trap cleanup EXIT

verify_binary_arch() {
  local bin_path="$1"
  local actual
  actual="$(lipo -archs "$bin_path" 2>/dev/null || true)"
  if [[ -z "$actual" ]]; then
    echo "错误：无法读取二进制架构：${bin_path}" >&2
    exit 1
  fi
  case "$ARCH" in
    arm64)
      if [[ "$actual" != "arm64" ]]; then
        echo "错误：${bin_path} 架构不符（期望 arm64，实际 ${actual}）" >&2
        exit 1
      fi
      ;;
    x86_64)
      if [[ "$actual" != "x86_64" ]]; then
        echo "错误：${bin_path} 架构不符（期望 x86_64，实际 ${actual}）" >&2
        exit 1
      fi
      ;;
    universal)
      if [[ " $actual " != *" arm64 "* || " $actual " != *" x86_64 "* ]]; then
        echo "错误：${bin_path} 架构不符（期望同时包含 arm64 与 x86_64，实际 ${actual}）" >&2
        exit 1
      fi
      ;;
  esac
}

extract_resolved_entitlements() {
  local bundle_path="$1"
  local xcent_candidate="$2"
  local out_plist="$3"

  if [[ "$SKIP_BUILD" -eq 0 && -f "$xcent_candidate" && -s "$xcent_candidate" ]]; then
    cp "$xcent_candidate" "$out_plist"
  else
    codesign -d --entitlements "$out_plist" --xml "$bundle_path" >/dev/null 2>&1 || true
  fi

  if [[ ! -s "$out_plist" ]] || ! plutil -lint "$out_plist" >/dev/null 2>&1; then
    echo "错误：未能从 ${bundle_path} 提取有效的已展开 entitlements（请确认构建期已正确配置签名与描述文件）。" >&2
    exit 1
  fi

  if grep -q '\$(' "$out_plist"; then
    echo "错误：${bundle_path} 的 entitlements 中仍包含未展开的 Xcode 变量 \$(...)：" >&2
    cat "$out_plist" >&2
    exit 1
  fi

  if [[ "${MACOS_SIGN_IDENTITY:-}" == "Developer ID Application"* ]]; then
    if [[ ! -f "${bundle_path}/Contents/embedded.provisionprofile" ]]; then
      echo "错误：${bundle_path} 缺少 Contents/embedded.provisionprofile（含 NetworkExtension 受限权限的 Developer ID 包必须嵌入描述文件，否则用户启动会被 AMFI 拦截）。" >&2
      exit 1
    fi
    local get_task_allow
    get_task_allow="$(/usr/libexec/PlistBuddy -c "Print :com.apple.security.get-task-allow" "$out_plist" 2>/dev/null || true)"
    if [[ "$get_task_allow" == "true" ]]; then
      echo "错误：${bundle_path} 的 entitlements 包含 com.apple.security.get-task-allow=true（误用了 Apple Development 开发描述文件而非 Developer ID 分发描述文件，公证必败）。" >&2
      exit 1
    fi
  fi
}

sign_frameworks_dir() {
  local fw_dir="$1"
  if [[ ! -d "$fw_dir" ]]; then
    return 0
  fi
  # 先签深度 >= 2 的嵌套 dylib，再签顶层 framework / dylib（由内向外）
  find "$fw_dir" -mindepth 2 -type f -name '*.dylib' -print0 | while IFS= read -r -d '' dylib; do
    codesign --force --options runtime --timestamp --sign "$MACOS_SIGN_IDENTITY" "$dylib"
  done
  find "$fw_dir" -maxdepth 1 \( -name '*.framework' -o -name '*.dylib' \) -print0 | while IFS= read -r -d '' fw; do
    codesign --force --options runtime --timestamp --sign "$MACOS_SIGN_IDENTITY" "$fw"
  done
}

# 1. Flutter build macos (release)
if [[ "$SKIP_BUILD" -eq 0 ]]; then
  echo "== Flutter build macos --release (arch=${ARCH}) =="
  if ! command -v flutter >/dev/null 2>&1; then
    echo "未找到 flutter，请确认 Flutter SDK 已加入 PATH。" >&2
    exit 1
  fi

  override_lines=()
  if [[ "$ARCH" != "universal" ]]; then
    override_lines+=(
      "ARCHS = ${ARCH}"
      "EXCLUDED_ARCHS = ${EXCLUDED_ARCH}"
      "ONLY_ACTIVE_ARCH = NO"
    )
  fi

  if [[ -n "${MACOS_TEAM_ID:-}" ]]; then
    override_lines+=("DEVELOPMENT_TEAM = ${MACOS_TEAM_ID}")
  fi
  if [[ -n "${MACOS_BUNDLE_ID:-}" ]]; then
    override_lines+=("BASE_BUNDLE_IDENTIFIER = ${MACOS_BUNDLE_ID}")
  fi
  if [[ -n "${MACOS_TUNNEL_BUNDLE_ID:-}" ]]; then
    override_lines+=("PACKET_TUNNEL_BUNDLE_IDENTIFIER = ${MACOS_TUNNEL_BUNDLE_ID}")
  fi

  effective_sign_style="${MACOS_CODE_SIGN_STYLE:-}"
  if [[ -z "$effective_sign_style" && ( -n "${MACOS_RUNNER_PROFILE_SPECIFIER:-}" || -n "${MACOS_TUNNEL_PROFILE_SPECIFIER:-}" ) ]]; then
    effective_sign_style="Manual"
  fi
  if [[ -n "$effective_sign_style" ]]; then
    override_lines+=("MACOS_CODE_SIGN_STYLE = ${effective_sign_style}")
  fi
  if [[ -n "${MACOS_RUNNER_PROFILE_SPECIFIER:-}" ]]; then
    override_lines+=("RUNNER_PROVISIONING_PROFILE_SPECIFIER = ${MACOS_RUNNER_PROFILE_SPECIFIER}")
  fi
  if [[ -n "${MACOS_TUNNEL_PROFILE_SPECIFIER:-}" ]]; then
    override_lines+=("PACKET_TUNNEL_PROVISIONING_PROFILE_SPECIFIER = ${MACOS_TUNNEL_PROFILE_SPECIFIER}")
  fi
  if [[ -n "${MACOS_SIGN_IDENTITY:-}" && ( -n "${MACOS_TEAM_ID:-}" || -n "${MACOS_RUNNER_PROFILE_SPECIFIER:-}" || -n "${MACOS_TUNNEL_PROFILE_SPECIFIER:-}" ) ]]; then
    override_lines+=("CODE_SIGN_IDENTITY = ${MACOS_SIGN_IDENTITY}")
  fi

  if [[ ${#override_lines[@]} -gt 0 ]]; then
    {
      echo "// Generated temporarily by scripts/build_macos.sh (auto-cleaned on exit)"
      printf '%s\n' "${override_lines[@]}"
    } > "$OVERRIDE_XCCONFIG"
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

# 1.5 校验主程序及内嵌扩展架构与 --arch 一致
echo "== 校验产物架构（期望 ${ARCH}）=="
verify_binary_arch "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
for ext in "${APP_BUNDLE}/Contents/PlugIns/"*.appex "${APP_BUNDLE}/Contents/Library/SystemExtensions/"*.systemextension; do
  [[ -d "$ext" ]] || continue
  for ext_bin in "${ext}/Contents/MacOS/"*; do
    [[ -f "$ext_bin" ]] || continue
    verify_binary_arch "$ext_bin"
  done
done

# 2. 可选 Developer ID 正式重签（未设置 MACOS_SIGN_IDENTITY 时保留 Xcode 原生签名）
if [[ -n "${MACOS_SIGN_IDENTITY:-}" ]]; then
  echo "== Developer ID 重签（${MACOS_SIGN_IDENTITY}）=="
  # 从内向外签名：Frameworks → 内嵌扩展（.appex / .systemextension）→ 主 App
  sign_frameworks_dir "${APP_BUNDLE}/Contents/Frameworks"

  for ext in "${APP_BUNDLE}/Contents/PlugIns/"*.appex "${APP_BUNDLE}/Contents/Library/SystemExtensions/"*.systemextension; do
    [[ -d "$ext" ]] || continue
    sign_frameworks_dir "${ext}/Contents/Frameworks"
    ext_base="$(basename "$ext")"
    ext_target="${ext_base%.*}"
    ext_xcent="build/macos/Build/Intermediates.noindex/Runner.build/Release/${ext_target}.build/${ext_base}.xcent"
    ext_ent="${SIGN_TMP_DIR}/${ext_base}.entitlements"
    extract_resolved_entitlements "$ext" "$ext_xcent" "$ext_ent"
    codesign --force --options runtime --timestamp --generate-entitlement-der \
      --entitlements "$ext_ent" \
      --sign "$MACOS_SIGN_IDENTITY" \
      "$ext"
  done

  runner_xcent="build/macos/Build/Intermediates.noindex/Runner.build/Release/Runner.build/${APP_NAME}.app.xcent"
  runner_ent="${SIGN_TMP_DIR}/Runner.entitlements"
  extract_resolved_entitlements "$APP_BUNDLE" "$runner_xcent" "$runner_ent"
  codesign --force --options runtime --timestamp --generate-entitlement-der \
    --entitlements "$runner_ent" \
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

if [[ -n "${MACOS_SIGN_IDENTITY:-}" ]]; then
  echo "== 签名 DMG =="
  codesign --force --timestamp --sign "$MACOS_SIGN_IDENTITY" "$DMG_PATH"
  codesign --verify --verbose=2 "$DMG_PATH"
fi

# 4. 可选 Apple 公证与装订（支持本地 APPLE_NOTARY_PROFILE 或 CI App Store Connect API Key）
notary_auth=()
notary_mode=""
if [[ -n "${APPLE_NOTARY_PROFILE:-}" ]]; then
  notary_auth=(--keychain-profile "$APPLE_NOTARY_PROFILE")
  notary_mode="profile=${APPLE_NOTARY_PROFILE}"
elif [[ -n "${APPLE_NOTARY_KEY_PATH:-}" || -n "${APPLE_NOTARY_KEY_ID:-}" ]]; then
  if [[ -z "${APPLE_NOTARY_KEY_PATH:-}" || -z "${APPLE_NOTARY_KEY_ID:-}" ]]; then
    echo "错误：使用 App Store Connect API Key 公证时，APPLE_NOTARY_KEY_PATH 与 APPLE_NOTARY_KEY_ID 必须同时设置。" >&2
    exit 1
  fi
  if [[ ! -f "$APPLE_NOTARY_KEY_PATH" ]]; then
    echo "错误：未找到公证 API Key 文件：${APPLE_NOTARY_KEY_PATH}" >&2
    exit 1
  fi
  notary_auth=(--key "$APPLE_NOTARY_KEY_PATH" --key-id "$APPLE_NOTARY_KEY_ID")
  if [[ -n "${APPLE_NOTARY_ISSUER_ID:-}" ]]; then
    notary_auth+=(--issuer "$APPLE_NOTARY_ISSUER_ID")
  fi
  notary_mode="api-key=${APPLE_NOTARY_KEY_ID}"
fi

if [[ ${#notary_auth[@]} -gt 0 ]]; then
  echo "== Apple Notarization（${notary_mode}）=="
  notary_json="${SIGN_TMP_DIR}/notary_result.json"
  set +e
  xcrun notarytool submit "$DMG_PATH" \
    "${notary_auth[@]}" \
    --wait \
    --timeout 30m \
    --output-format json > "$notary_json"
  notary_rc=$?
  set -e
  cat "$notary_json"

  read -r notary_status notary_id < <(
    /usr/bin/python3 - "$notary_json" <<'PY'
import json, sys
try:
    with open(sys.argv[1], 'r', encoding='utf-8') as f:
        data = json.load(f)
    print(data.get('status', ''), data.get('id', ''))
except Exception:
    print('', '')
PY
  )

  if [[ "$notary_rc" -ne 0 || "$notary_status" != "Accepted" ]]; then
    echo "错误：Apple 公证失败（exit=${notary_rc}, status=${notary_status:-unknown}, id=${notary_id:-none}）" >&2
    if [[ -n "${notary_id:-}" ]]; then
      echo "== 拉取 Apple 公证详细日志（id=${notary_id}）==" >&2
      xcrun notarytool log "$notary_id" "${notary_auth[@]}" >&2 || true
    fi
    exit 1
  fi

  xcrun stapler staple "$DMG_PATH"
  xcrun stapler validate "$DMG_PATH"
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
