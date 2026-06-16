#!/bin/bash
# skills-hub-health-check.sh — Skills Hub 健康检查脚本
# Usage: ./skills-hub-health-check.sh

set -e

ERRORS=0

echo "=== Skills Hub 健康检查 ==="
echo ""

# 1. 检查 optional-skills 目录
echo "[1/4] 检查 optional-skills 目录..."
if [ -d "$HOME/.hermes/optional-skills" ]; then
    COUNT=$(find "$HOME/.hermes/optional-skills" -name "SKILL.md" | wc -l)
    echo "  ✓ 目录存在，包含 $COUNT 个技能"
else
    echo "  ✗ 目录缺失！运行以下命令修复："
    echo "    git clone --depth 1 https://github.com/NousResearch/hermes-agent.git /tmp/hermes-repo"
    echo "    cp -r /tmp/hermes-repo/optional-skills ~/.hermes/optional-skills"
    ERRORS=$((ERRORS + 1))
fi

# 2. 检查 GitHub API 限制
echo ""
echo "[2/4] 检查 GitHub API 限制..."
RATE_LIMIT=$(curl -s https://api.github.com/rate_limit 2>/dev/null || echo '{}')
REMAINING=$(echo "$RATE_LIMIT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('rate',{}).get('remaining','unknown'))")
if [ "$REMAINING" = "unknown" ]; then
    echo "  ⚠ 无法获取 API 限制状态"
elif [ "$REMAINING" -lt 10 ]; then
    echo "  ✗ 剩余请求数过少: $REMAINING"
    echo "    建议: export GITHUB_TOKEN=ghp_xxx 或等待重置"
    ERRORS=$((ERRORS + 1))
else
    echo "  ✓ 剩余请求数: $REMAINING"
fi

# 3. 检查 lark-cli 认证
echo ""
echo "[3/4] 检查 lark-cli 认证..."
if command -v lark-cli >/dev/null 2>&1; then
    AUTH_STATUS=$(lark-cli auth status 2>&1 || true)
    if echo "$AUTH_STATUS" | grep -q "Identity: user"; then
        echo "  ✓ 已认证为用户"
    else
        echo "  ✗ 未认证或认证过期"
        echo "    建议: lark-cli auth login --no-wait --domain drive,docs,wiki"
        ERRORS=$((ERRORS + 1))
    fi
else
    echo "  ⚠ lark-cli 未安装"
fi

# 4. 测试 skills browse
echo ""
echo "[4/4] 测试 skills browse..."
if hermes skills browse --page 1 >/dev/null 2>&1; then
    echo "  ✓ skills browse 正常"
else
    echo "  ✗ skills browse 失败"
    ERRORS=$((ERRORS + 1))
fi

echo ""
echo "=== 检查结果 ==="
if [ "$ERRORS" -eq 0 ]; then
    echo "✓ 全部通过"
    exit 0
else
    echo "✗ 发现 $ERRORS 个问题，请按上方建议修复"
    exit 1
fi
