#!/usr/bin/env bash
# App 发版前就绪检查（推 v* tag 前本地必跑；Git Bash / CI 均可直接执行）。
#
# 拦截历史踩坑：dependency_overrides 的 path 联调段处于启用态时推 tag——
# CI 不拉取上级目录的插件源码，构建必然失败。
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
echo "检查全部通过。"
