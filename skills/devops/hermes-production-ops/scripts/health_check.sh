#!/bin/bash
# 南星健康检查 — 每次 config 变更或 Gateway 重启后运行
# 用法: bash ~/.hermes/scripts/health_check.sh
# 属于: hermes-production-ops skill

GREEN='\033[0;32m'; RED='\033[0;31m'; NC='\033[0m'
PASS=0; FAIL=0

check() {
    local label="$1"; local cmd="$2"
    if eval "$cmd" &>/dev/null; then
        echo -e "  ${GREEN}✅${NC} $label"
        ((PASS++))
    else
        echo -e "  ${RED}❌${NC} $label"
        ((FAIL++))
    fi
}

echo "=== 南星健康检查 $(date '+%H:%M:%S') ==="

echo "[模型通路]"
check "moon-bridge 监听 8790"              "ss -tlnp | grep -q ':8790'"
check "模型列表 API 可达"                   "curl -sf --max-time 5 http://127.0.0.1:8790/v1/models"

echo "[Hermes Gateway]"
check "Gateway 运行中"                      "systemctl --user is-active -q hermes-gateway.service"
check "飞书 WebSocket 已连接"               "journalctl --user -u hermes-gateway.service --since '5 min ago' --no-pager 2>/dev/null | grep -q 'connected to wss'"

echo "[系统资源]"
check "磁盘空间 >10%"                        'df / | awk "NR==2{exit(\$5+0>=90)}"'
check "内存可用 >300M"                       'free -m | awk "NR==2{exit(\$7+0<300)}"'

echo ""
if [ $FAIL -eq 0 ]; then
    echo -e "${GREEN}✅ 全部通过 ($PASS/$(($PASS+$FAIL)))${NC}"
else
    echo -e "${RED}⚠️  $FAIL 项异常 — 别急着离开${NC}"
fi
exit $FAIL
