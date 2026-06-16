#!/bin/bash
# Codex profile 切换脚本 — 同时更新 Codex config.toml 和 cc-connect model
# 用法: source ~/.codex/switch-profile.sh daily|work
MODE="${1:-daily}"
PROFILE="$HOME/.codex/profiles/${MODE}.toml"
CC_CONFIG="$HOME/.cc-connect/config.toml"

if [ ! -f "$PROFILE" ]; then
  echo "Profile not found: $PROFILE"; echo "Available: daily | work"; exit 1
fi

cp "$PROFILE" "$HOME/.codex/config.toml"

MODEL=$(grep '^model = ' "$PROFILE" | grep -oP '"([^"]+)"' | head -1 | tr -d '"')
if [ -n "$MODEL" ]; then
  sed -i "s/^model = \".*\"/model = \"$MODEL\"/" "$CC_CONFIG"
fi
echo "Switched to ${MODE} (model: ${MODEL})"
echo "Restart: systemctl --user restart cc-connect.service"
