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
# 用法：在 clash_sing_app 仓库根执行 ./scripts/check_release_ready.sh
set -euo pipefail

cd "$(dirname "$0")/.."

if grep -A 2 '^dependency_overrides:' pubspec.yaml | grep -q '^[[:space:]]*flutter_sing_box:'; then
  echo "✗ dependency_overrides 中的 flutter_sing_box path override 处于启用态："
  grep -A 2 '^dependency_overrides:' pubspec.yaml | sed 's/^/    /'
  echo "  提交/发版前务必注释还原并 flutter pub get 验证（见 AGENTS.md「提交前必查」）"
  exit 1
fi

echo "✓ pubspec 无启用的 flutter_sing_box path override。"

# —— 构建号校验 ——
CURRENT_VERSION=$(grep -m1 '^version:' pubspec.yaml | sed 's/^version:[[:space:]]*//' | tr -d '\r')
CURRENT_BUILD=${CURRENT_VERSION##*+}
if [[ "${CURRENT_BUILD}" == "${CURRENT_VERSION}" || ! "${CURRENT_BUILD}" =~ ^[0-9]+$ ]]; then
  echo "✗ pubspec version 缺少有效的 +N 构建号：${CURRENT_VERSION}"
  exit 1
fi

# 1) 与最近 v* tag 的构建号比较（严格递增）
LATEST_TAG=$(git describe --tags --abbrev=0 --match 'v*' 2>/dev/null || true)
if [[ -n "${LATEST_TAG}" ]]; then
  PREV_BUILD=$(
    git show "${LATEST_TAG}:pubspec.yaml" 2>/dev/null \
      | grep -m1 '^version:' \
      | sed 's/^version:[[:space:]]*//' \
      | tr -d '\r' \
      | sed 's/.*+//' || true
  )
  if [[ "${PREV_BUILD}" =~ ^[0-9]+$ ]]; then
    if (( 10#${CURRENT_BUILD} <= 10#${PREV_BUILD} )); then
      echo "✗ 构建号未递增：当前 ${CURRENT_BUILD}（${CURRENT_VERSION}）≤ 最近 tag ${LATEST_TAG} 的 ${PREV_BUILD}"
      echo "  last_run_version（迁移步骤门槛）依赖 build number 每次发版递增，请调大 pubspec 的 +N"
      exit 1
    fi
    echo "✓ 构建号 ${CURRENT_BUILD} > 最近 tag ${LATEST_TAG} 的 ${PREV_BUILD}。"
  else
    echo "⚠ 无法从 tag ${LATEST_TAG} 解析构建号，跳过递增校验。"
  fi
else
  echo "⚠ 未找到 v* tag，跳过构建号递增校验（非 git 环境或首次发版）。"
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
    echo "✗ kV1MigrationBuild（${MIGRATION_BUILD}）> pubspec 构建号（${CURRENT_BUILD}）"
    echo "  门槛常量指向未来版本，首发版本会被误判为已迁移，迁移不会执行。"
    exit 1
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
      echo "✗ 迁移门槛常量已被修改：当前 ${MIGRATION_BUILD}，最近 tag ${LATEST_TAG} 为 ${PREV_MIGRATION_BUILD}"
      echo "  已发布的门槛常量必须冻结；新的迁移步骤用新的常量，不要改本值。"
      exit 1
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
