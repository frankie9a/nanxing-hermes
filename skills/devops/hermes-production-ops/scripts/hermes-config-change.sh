#!/bin/bash
# hermes-config-change.sh — Hermes 配置变更标准化工作流
# Usage: ./hermes-config-change.sh <old_provider> <old_model> <new_provider> <new_model>

set -e

OLD_PROVIDER="$1"
OLD_MODEL="$2"
NEW_PROVIDER="$3"
NEW_MODEL="$4"

if [ -z "$OLD_PROVIDER" ] || [ -z "$NEW_PROVIDER" ]; then
    echo "Usage: $0 <old_provider> <old_model> <new_provider> <new_model>"
    exit 1
fi

echo "=== Step 1: 备份当前配置 ==="
BACKUP="$HOME/.hermes/config.yaml.bak.$(date +%Y%m%d-%H%M%S)"
cp "$HOME/.hermes/config.yaml" "$BACKUP"
echo "✓ 备份: $BACKUP"

echo "=== Step 2: 扫描硬编码引用 ==="
grep -rn "${OLD_PROVIDER}\|${OLD_MODEL}" "$HOME/.hermes/scripts/" --include="*.py" --include="*.sh" -l 2>/dev/null || echo "无硬编码引用"

echo "=== Step 3: 修改 config.yaml（请手动执行 patch）==="
echo "请使用 patch 工具修改 config.yaml 中的 model.default 和 model.provider"

echo "=== Step 4: 同步更新脚本（请手动执行 patch）==="
echo "请更新 gateway-health-check.py 等脚本中的硬编码值"

echo "=== Step 5: 验证 ==="
python3 -c "import yaml; yaml.safe_load(open('$HOME/.hermes/config.yaml')); print('✓ YAML OK')"

echo "=== Step 6: 生成 Golden Config ==="
GOLDEN="$HOME/.hermes/config.yaml.production-stable-$(date +%Y%m%d_%H%M%S).bak"
cp "$HOME/.hermes/config.yaml" "$GOLDEN"
echo "✓ Golden Config: $GOLDEN"

echo "=== 完成 ==="
