#!/bin/bash
# Codex Provider 一键切换脚本
# Usage: ~/.codex/switch-provider.sh [volc|ofoxai]
# 飞书指令映射：老唐说"切DeepSeek" → volc，"切GPT" → ofoxai

set -e

PROVIDER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROFILES_DIR="$SCRIPT_DIR/profiles"
CONFIG="$SCRIPT_DIR/config.toml"
CC_CONFIG="$HOME/.cc-connect/config.toml"

usage() {
    echo "Usage: $0 <provider>"
    echo "  volc     → DeepSeek V4 Pro (火山引擎，需代理)"
    echo "  ofoxai   → GPT-5.4-mini (ofoxai，直连)"
    echo ""
    echo "Profiles available:"
    ls "$PROFILES_DIR"/*.toml 2>/dev/null | xargs -n1 basename | sed 's/.toml//' | grep -E "volc|ofoxai" | sed 's/^/  /'
    exit 1
}

[ -z "$PROVIDER" ] && usage

case "$PROVIDER" in
    volc|deepseek)
        PROFILE="volc-deepseek-pro"
        MODEL="deepseek-v4-pro-260425"
        ;;
    ofoxai|gpt)
        PROFILE="ofoxai-gpt-current"
        MODEL="gpt-5.4-mini"
        ;;
    *)
        echo "Unknown provider: $PROVIDER"
        usage
        ;;
esac

PROFILE_FILE="$PROFILES_DIR/${PROFILE}.toml"
[ ! -f "$PROFILE_FILE" ] && echo "Profile not found: $PROFILE_FILE" && exit 1

echo "=== Switching to $PROVIDER ==="

# 1. Backup current config
BACKUP="$CONFIG.bak.$(date +%Y%m%d-%H%M%S)"
cp "$CONFIG" "$BACKUP"
echo "Backup: $BACKUP"

# 2. Switch Codex config
cp "$PROFILE_FILE" "$CONFIG"
echo "Codex config → $PROFILE"

# 3. Sync cc-connect model
if [ -f "$CC_CONFIG" ]; then
    sed -i "s/^model = \".*\"/model = \"$MODEL\"/" "$CC_CONFIG"
    echo "cc-connect model → $MODEL"
fi

# 4. Restart cc-connect
systemctl --user restart cc-connect.service
echo "cc-connect restarted"

# 5. Start proxy if volc
if [ "$PROVIDER" = "volc" ] || [ "$PROVIDER" = "deepseek" ]; then
    if ! ss -tlnp | grep -q 8791; then
        nohup python3 "$SCRIPT_DIR/volc_proxy.py" >> "$SCRIPT_DIR/volc_proxy.log" 2>&1 &
        sleep 1
        echo "volc_proxy started on :8791"
    else
        echo "volc_proxy already running"
    fi
fi

echo "=== Done ==="
grep "^model" "$CONFIG" | head -2
