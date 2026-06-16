#!/bin/bash
# 南星 Hermes oneshot bridge — 供远端 SSH 调用
# 用法: ssh user@host "/path/to/nanxing-reply.sh 问题文本"
# 
# 基于 hermes -z (--oneshot) 模式：纯文本 stdout，无 banner、无 spinner
# 适用于微光中间件 cron、远程健康检查等无需交互的场景
#
# 部署：放入 ~/.hermes/scripts/，远端 SSH 调用时传完整路径
# 依赖：hermes CLI 已安装，venv 路径需按版本调整

HERMES_VENV="${HERMES_VENV:-$HOME/.hermes/hermes-agent-v0.14.0/venv/bin/hermes}"
MODEL="${HERMES_BRIDGE_MODEL:-deepseek-v4-pro}"
PROVIDER="${HERMES_BRIDGE_PROVIDER:-deepseek}"

if [ -z "$1" ]; then
    echo "用法: $0 <问题文本>" >&2
    exit 1
fi

exec "$HERMES_VENV" -z "$1" -m "$MODEL" --provider "$PROVIDER" --yolo 2>/dev/null
