#!/usr/bin/env bash
# App 发版前就绪检查（推 v* tag 前本地必跑；Git Bash / CI 均可直接执行）。
#
# 拦截历史踩坑：
# 1. dependency_overrides 的 path 联调段处于启用态时推 tag——
#    CI 不拉取上级目录的插件源码，构建必然失败。
# 2. build number（pubspec 的 +N）未递增——迁移步骤门槛 last_run_version
#    存的是整数 build number，依赖每次发版严格递增；漏升 +N 会让老用户
#    的迁移判定出错。
# 3. kV1MigrationBuild（迁移门槛常量）大于本次构建号，或已随 tag 发布后
#    又被修改——常量是迁移首发版本号，发布后必须冻结。改大它会让已迁移
#    用户重跑 v1，用旧 MMKV 快照覆盖 SQLite 中的现有数据（旧数据迁移后
#    不会删除）。新增迁移步骤请用新的常量，不要修改本值。
#
# 用法：
#   ./scripts/check_release_ready.sh                        # 本地打 tag 前校验（默认）
#   ./scripts/check_release_ready.sh --tag v2.5.0           # CI 推送 v* tag 后校验（release.yml）
#   ./scripts/check_release_ready.sh --pr [--base <branch>] # PR 检查（ci.yml）
set -euo pipefail

cd "$(dirname "$0")/.."

fail() {
  local msg="$1"
  shift
  if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then
    echo "::error::${msg}"
  fi
  echo "✗ ${msg}"
  for extra in "$@"; do
    echo "  ${extra}"
  done
  exit 1
}

notice() {
  local msg="$1"
  if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then
    echo "::notice::${msg}"
  else
    echo "ℹ ${msg}"
  fi
}

MODE="local"
RELEASE_TAG=""
BASE_BRANCH=""
BASE_SET=0

while (( $# > 0 )); do
  case "$1" in
    --tag)
      if (( $# < 2 )) || [[ -z "$2" ]]; then
        fail "参数错误：--tag 需要提供版本号（如 v2.5.0）。"
      fi
      if [[ "${MODE}" == "pr" ]]; then
        fail "参数错误：--tag 不能与 --pr 同时使用。"
      fi
      if [[ ! "$2" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; then
        fail "参数错误：无效的 tag 格式：$2（应类似 v2.5.0 或 v2.5.0-beta.1）。"
      fi
      MODE="tag"
      RELEASE_TAG="$2"
      shift 2
      ;;
    --pr)
      if [[ "${MODE}" == "tag" ]]; then
        fail "参数错误：--pr 不能与 --tag 同时使用。"
      fi
      MODE="pr"
      shift
      ;;
    --base)
      if (( $# < 2 )); then
        fail "参数错误：--base 需要提供分支名。"
      fi
      BASE_BRANCH="$2"
      BASE_SET=1
      shift 2
      ;;
    *)
      fail "未知参数：$1" \
        "用法：./scripts/check_release_ready.sh [--tag vX.Y.Z | --pr [--base <branch>]]"
      ;;
  esac
done

if (( BASE_SET == 1 )) && [[ "${MODE}" != "pr" ]]; then
  fail "参数错误：--base 仅用于 --pr 模式。"
fi

if grep -A 2 '^dependency_overrides:' pubspec.yaml | grep -q '^[[:space:]]*flutter_sing_box:'; then
  OVERRIDE_LINES=$(grep -A 2 '^dependency_overrides:' pubspec.yaml | sed 's/^/    /')
  fail "dependency_overrides 中的 flutter_sing_box path override 处于启用态：" \
    "${OVERRIDE_LINES}" \
    "提交/发版前务必注释还原并 flutter pub get 验证（见 AGENTS.md「提交前必查」）"
fi

echo "✓ pubspec 无启用的 flutter_sing_box path override。"

# —— 版本号与构建号校验 ——
CURRENT_VERSION=$(grep -m1 '^version:' pubspec.yaml | sed 's/^version:[[:space:]]*//' | tr -d '\r')
PUBSPEC_VER=${CURRENT_VERSION%%+*}
CURRENT_BUILD=${CURRENT_VERSION##*+}
if [[ -z "${PUBSPEC_VER}" || "${CURRENT_BUILD}" == "${CURRENT_VERSION}" || ! "${CURRENT_BUILD}" =~ ^[0-9]+$ ]]; then
  fail "pubspec version 缺少有效的 X.Y.Z+N 格式：${CURRENT_VERSION}"
fi

if [[ "${MODE}" == "tag" ]]; then
  EXPECTED_VER="${RELEASE_TAG#v}"
  if [[ "${PUBSPEC_VER}" != "${EXPECTED_VER}" ]]; then
    fail "tag 版本 (${RELEASE_TAG} → ${EXPECTED_VER}) 与 pubspec.yaml 版本 (${CURRENT_VERSION} → ${PUBSPEC_VER}) 不一致。"
  fi
  echo "✓ tag ${RELEASE_TAG} 与 pubspec.yaml 版本（${CURRENT_VERSION}）一致。"
fi

# 1) 解析基线 tag：
#    - --tag 模式只看 HEAD 祖先并排除自身，避免新 tag 刚推上时自己比自己，
#      也确保在 main 继续前进后重跑旧 tag 时仍对比它的实际前驱；
#    - 本地 / --pr 模式同时参考 origin/main（或本地 main），避免 develop 尚未
#      合回 main 时漏掉已发布的最新 tag。
if [[ "${MODE}" == "tag" ]]; then
  LATEST_TAG=$(git describe --tags --abbrev=0 --match 'v*' --exclude "${RELEASE_TAG}" 2>/dev/null || true)
else
  LATEST_TAG=$(git describe --tags --abbrev=0 --match 'v*' 2>/dev/null || true)
  MAIN_REF=""
  if git show-ref --verify --quiet refs/remotes/origin/main; then
    MAIN_REF="refs/remotes/origin/main"
  elif git show-ref --verify --quiet refs/heads/main; then
    MAIN_REF="refs/heads/main"
  fi
  if [[ -n "${MAIN_REF}" ]]; then
    TAG_MAIN=$(git describe --tags --abbrev=0 --match 'v*' "${MAIN_REF}" 2>/dev/null || true)
    if [[ -n "${TAG_MAIN}" ]]; then
      if [[ -z "${LATEST_TAG}" ]] || git merge-base --is-ancestor "${LATEST_TAG}" "${TAG_MAIN}" 2>/dev/null; then
        LATEST_TAG="${TAG_MAIN}"
      fi
    fi
  fi
fi

if [[ -n "${LATEST_TAG}" ]]; then
  PREV_RAW_VER=$(
    git show "${LATEST_TAG}:pubspec.yaml" 2>/dev/null \
      | grep -m1 '^version:' \
      | sed 's/^version:[[:space:]]*//' \
      | tr -d '\r' || true
  )
  PREV_VER=${PREV_RAW_VER%%+*}
  PREV_BUILD=${PREV_RAW_VER##*+}
  if [[ "${PREV_BUILD}" =~ ^[0-9]+$ && "${PREV_BUILD}" != "${PREV_RAW_VER}" ]]; then
    case "${MODE}" in
      local)
        if (( 10#${CURRENT_BUILD} <= 10#${PREV_BUILD} )); then
          fail "构建号未递增：当前 ${CURRENT_BUILD}（${CURRENT_VERSION}）≤ 最近 tag ${LATEST_TAG} 的 ${PREV_BUILD}" \
            "last_run_version（迁移步骤门槛）依赖 build number 每次发版递增，请调大 pubspec 的 +N"
        fi
        if git show-ref --verify --quiet "refs/tags/v${PUBSPEC_VER}"; then
          fail "版本号未递增：pubspec 版本 ${PUBSPEC_VER}（${CURRENT_VERSION}）对应的 tag v${PUBSPEC_VER} 已存在（若已在本地打好该 tag，请改用 --tag v${PUBSPEC_VER} 校验）"
        fi
        echo "✓ 构建号 ${CURRENT_BUILD} > 最近 tag ${LATEST_TAG} 的 ${PREV_BUILD}，且 v${PUBSPEC_VER} 尚未打 tag。"
        ;;
      tag)
        if (( 10#${CURRENT_BUILD} <= 10#${PREV_BUILD} )); then
          fail "构建号未递增：当前 ${CURRENT_BUILD}（${CURRENT_VERSION}）≤ 上一版本 tag ${LATEST_TAG} 的 ${PREV_BUILD}" \
            "last_run_version（迁移步骤门槛）依赖 build number 每次发版递增，请调大 pubspec 的 +N"
        fi
        echo "✓ 构建号 ${CURRENT_BUILD} > 上一版本 tag ${LATEST_TAG} 的 ${PREV_BUILD}。"
        ;;
      pr)
        if (( 10#${CURRENT_BUILD} < 10#${PREV_BUILD} )); then
          fail "构建号回退：当前 ${CURRENT_BUILD}（${CURRENT_VERSION}）< 最近 tag ${LATEST_TAG} 的 ${PREV_BUILD}"
        elif [[ -n "${PREV_VER}" && "${PUBSPEC_VER}" != "${PREV_VER}" ]]; then
          if (( 10#${CURRENT_BUILD} <= 10#${PREV_BUILD} )); then
            fail "版本号已变更为 ${PUBSPEC_VER}（最近 tag ${LATEST_TAG} 为 ${PREV_VER}），但构建号未递增：当前 ${CURRENT_BUILD} ≤ ${PREV_BUILD}" \
              "请同步调大 pubspec.yaml 中的 +N 构建号。"
          fi
          if git show-ref --verify --quiet "refs/tags/v${PUBSPEC_VER}"; then
            fail "版本号 ${PUBSPEC_VER} 对应的 tag v${PUBSPEC_VER} 已存在"
          fi
          echo "✓ 发版版本已就绪：${CURRENT_VERSION}（基线 ${LATEST_TAG}: ${PREV_RAW_VER}）。"
        elif (( 10#${CURRENT_BUILD} > 10#${PREV_BUILD} )); then
          if git show-ref --verify --quiet "refs/tags/v${PUBSPEC_VER}"; then
            fail "构建号已递增至 ${CURRENT_BUILD}，但版本号 ${PUBSPEC_VER} 对应的 tag v${PUBSPEC_VER} 已存在，请同步递增主版本号"
          fi
          echo "✓ 构建号 ${CURRENT_BUILD} > 最近 tag ${LATEST_TAG} 的 ${PREV_BUILD}，且 v${PUBSPEC_VER} 尚未打 tag。"
        else
          echo "✓ 版本号（${CURRENT_VERSION}）与最近 tag ${LATEST_TAG} 相同，未发生回退。"
          if [[ "${BASE_BRANCH}" == "main" ]]; then
            notice "当前版本（${CURRENT_VERSION}）与最近 tag ${LATEST_TAG} 相同；若本 PR 用于发版，请同步递增 pubspec.yaml 的 version 与 +N 构建号。"
          fi
        fi
        ;;
    esac
  else
    echo "⚠ 无法从 tag ${LATEST_TAG} 解析构建号，跳过递增校验。"
  fi
else
  echo "⚠ 未找到基线 v* tag，跳过构建号递增校验（非 git 环境或首次发版）。"
fi

# 2) kV1MigrationBuild：迁移首发版本号，发布后冻结
#    注意不是「每次发版都等于构建号」——那样下一版会强制修改常量，而已
#    发布的常量一旦改大，已迁移用户会重跑 v1（旧 MMKV 数据仍在，会用升级
#    时的快照覆盖 SQLite 中的现有数据）。
MIGRATION_BUILD=$(
  grep -m1 'const int kV1MigrationBuild' lib/src/storage/db/migration_runner.dart \
    | sed -n 's/.*=[[:space:]]*\([0-9]\{1,\}\).*/\1/p'
)
PREV_MIGRATION_BUILD=""
if [[ -z "${MIGRATION_BUILD}" ]]; then
  echo "⚠ 未找到 kV1MigrationBuild 常量，跳过一致性校验。"
else
  # 2a) 常量不得大于本次构建号：指向未来会让首发版本被误判为「已迁移过」
  if (( 10#${MIGRATION_BUILD} > 10#${CURRENT_BUILD} )); then
    fail "kV1MigrationBuild（${MIGRATION_BUILD}）> pubspec 构建号（${CURRENT_BUILD}）" \
      "门槛常量指向未来版本，首发版本会被误判为已迁移，迁移不会执行。"
  fi

  # 2b) 已随 tag 发布过的常量必须冻结：与最近 tag 中的值比对，改大它会让
  #     已迁移用户重跑 v1 并覆盖 SQLite 现有数据
  if [[ -n "${LATEST_TAG}" ]]; then
    PREV_MIGRATION_BUILD=$(
      git show "${LATEST_TAG}:lib/src/storage/db/migration_runner.dart" 2>/dev/null \
        | grep -m1 'const int kV1MigrationBuild' \
        | sed -n 's/.*=[[:space:]]*\([0-9]\{1,\}\).*/\1/p' || true
    )
    if [[ -n "${PREV_MIGRATION_BUILD}" && "${MIGRATION_BUILD}" != "${PREV_MIGRATION_BUILD}" ]]; then
      fail "迁移门槛常量已被修改：当前 ${MIGRATION_BUILD}，最近 tag ${LATEST_TAG} 为 ${PREV_MIGRATION_BUILD}" \
        "已发布的门槛常量必须冻结；新的迁移步骤用新的常量，不要改本值。"
    fi
  fi

  if [[ "${MIGRATION_BUILD}" == "${CURRENT_BUILD}" ]]; then
    echo "✓ kV1MigrationBuild 与构建号一致（${CURRENT_BUILD}，本版为首发迁移版本）。"
  elif [[ -n "${PREV_MIGRATION_BUILD}" ]]; then
    echo "✓ kV1MigrationBuild（${MIGRATION_BUILD}）已随 ${LATEST_TAG} 发布并冻结（当前构建号 ${CURRENT_BUILD}）。"
  else
    echo "✓ kV1MigrationBuild（${MIGRATION_BUILD}）≤ 构建号（${CURRENT_BUILD}），常量未指向未来版本。"
  fi
fi

echo "检查全部通过。"
