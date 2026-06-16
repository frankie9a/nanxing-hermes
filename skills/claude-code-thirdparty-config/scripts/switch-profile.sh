#!/bin/bash
# Codex profile 切换脚本
# 用法：source ~/.codex/switch-profile.sh daily|work
MODE="${1:-daily}"
PROFILE="$HOME/.codex/profiles/${MODE}.toml"
CC_CONFIG="$HOME/.cc-connect/config.toml"

if [ ! -f "$PROFILE" ]; then
  echo "❌ Profile 不存在: $PROFILE"; echo "可用: daily | work"; exit 1
fi

cp "$PROFILE" "$HOME/.codex/config.toml"

MODEL=$(grep '^model = ' "$PROFILE" | grep -oP '"([^"]+)"' | head -1 | tr -d '"')
if [ -n "$MODEL" ]; then
  sed -i "s/^model = \".*\"/model = \"$MODEL\"/" "$CC_CONFIG"
fi
echo "✅ 已切换到 ${MODE}（模型: ${MODEL}）"
echo "⚠️ 需手动重启 cc-connect: systemctl --user restart cc-connect.service"
