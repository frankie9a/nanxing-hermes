#!/bin/bash
#
# 南星日志清理脚本（修复版）
# 功能：按保留天数清理旧日志、压缩超大日志、统计清理效果
# 执行：自动（每天凌晨3:30 via cron）或手动执行
# 兼容：Hermes Agent 日志目录结构
#

set -uo pipefail

# ============ 可配参数 ============
HERMES_HOME="${HERMES_HOME:-/home/agentuser/.hermes}"
DAYS_LOG=30           # 主日志保留天数（agent.log, errors.log）
DAYS_SESSION=15       # 会话记录保留天数（sessions/）
DAYS_GATEWAY=30       # gateway.log 保留天数
DAYS_CRON_OUTPUT=7    # cron 输出保留天数
DAYS_TEMP=1           # /tmp 临时文件保留天数
COMPRESS_SIZE_MB=50   # 超过此大小的日志自动 gzip 压缩
CLEANUP_LOG="$HERMES_HOME/log-cleanup.log"
# ================================

mkdir -p "$(dirname "$CLEANUP_LOG")"

echo "================================================" >> "$CLEANUP_LOG"
echo "[$(date '+%Y-%m-%d %H:%M:%S')] 开始清理旧日志..." >> "$CLEANUP_LOG"
echo "" >> "$CLEANUP_LOG"

TOTAL_DELETED=0

# ---- 1. 清理 Hermes 主日志 ----
echo ">>> 清理主日志（保留 ${DAYS_LOG} 天）..." >> "$CLEANUP_LOG"
COUNT=$(find "$HERMES_HOME/logs" -name "*.log" -mtime +$DAYS_LOG -type f -delete -print 2>/dev/null | wc -l)
TOTAL_DELETED=$((TOTAL_DELETED + COUNT))
echo "  删除：${COUNT} 个文件" >> "$CLEANUP_LOG"

# ---- 2. 清理 gateway.log ----
echo ">>> 清理 gateway.log（保留 ${DAYS_GATEWAY} 天）..." >> "$CLEANUP_LOG"
if [ -f "$HERMES_HOME/gateway.log" ]; then
    COUNT=$(find "$HERMES_HOME" -maxdepth 1 -name "gateway.log" -mtime +$DAYS_GATEWAY -type f -delete -print 2>/dev/null | wc -l)
    echo "  删除：${COUNT} 个文件" >> "$CLEANUP_LOG"
fi

# ---- 3. 清理会话记录 ----
echo ">>> 清理会话记录（保留 ${DAYS_SESSION} 天）..." >> "$CLEANUP_LOG"
COUNT=0
if [ -d "$HERMES_HOME/sessions" ]; then
    COUNT=$(find "$HERMES_HOME/sessions" -name "*.json" -mtime +$DAYS_SESSION -type f -delete -print 2>/dev/null | wc -l)
fi
TOTAL_DELETED=$((TOTAL_DELETED + COUNT))
echo "  删除：${COUNT} 个文件" >> "$CLEANUP_LOG"

# ---- 4. 清理 cron 输出 ----
echo ">>> 清理 cron 输出（保留 ${DAYS_CRON_OUTPUT} 天）..." >> "$CLEANUP_LOG"
COUNT=0
if [ -d "$HERMES_HOME/cron/output" ]; then
    COUNT=$(find "$HERMES_HOME/cron/output" -type f -mtime +$DAYS_CRON_OUTPUT -delete -print 2>/dev/null | wc -l)
fi
TOTAL_DELETED=$((TOTAL_DELETED + COUNT))
echo "  删除：${COUNT} 个文件" >> "$CLEANUP_LOG"

# ---- 5. 清理 /tmp 临时文件 ----
echo ">>> 清理临时文件（保留 ${DAYS_TEMP} 天）..." >> "$CLEANUP_LOG"
COUNT=0
COUNT=$((COUNT + $(find /tmp -maxdepth 1 -user agentuser -name "hermes_*" -mtime +$DAYS_TEMP -type f -delete -print 2>/dev/null | wc -l)))
COUNT=$((COUNT + $(find /tmp -maxdepth 1 -user agentuser -name "hermes-snap-*" -mtime +$DAYS_TEMP -type f -delete -print 2>/dev/null | wc -l)))
COUNT=$((COUNT + $(find /tmp -maxdepth 1 -user agentuser -name "hermes-cwd-*" -mtime +$DAYS_TEMP -type f -delete -print 2>/dev/null | wc -l)))
TOTAL_DELETED=$((TOTAL_DELETED + COUNT))
echo "  删除：${COUNT} 个文件" >> "$CLEANUP_LOG"

# ---- 6. 压缩超大日志 ----
echo ">>> 检查超大日志（> ${COMPRESS_SIZE_MB}MB）..." >> "$CLEANUP_LOG"
LARGE_LOGS=$(find "$HERMES_HOME/logs" -name "*.log" -size "+${COMPRESS_SIZE_MB}M" -type f ! -name "*.gz" 2>/dev/null)
COMPRESSED=0
if [ -n "$LARGE_LOGS" ]; then
    while IFS= read -r log; do
        size=$(du -h "$log" | cut -f1)
        echo "  压缩：$log（${size}）" >> "$CLEANUP_LOG"
        gzip "$log" 2>/dev/null && COMPRESSED=$((COMPRESSED + 1))
    done <<< "$LARGE_LOGS"
    echo "  压缩完成：${COMPRESSED} 个文件" >> "$CLEANUP_LOG"
else
    echo "  无超大日志文件" >> "$CLEANUP_LOG"
fi

# ---- 7. 清理 wg2 profile 日志 ----
if [ -d "$HERMES_HOME/profiles/wg2/logs" ]; then
    echo ">>> 清理 wg2 profile 日志（保留 ${DAYS_LOG} 天）..." >> "$CLEANUP_LOG"
    COUNT=$(find "$HERMES_HOME/profiles/wg2/logs" -name "*.log" -mtime +$DAYS_LOG -type f -delete -print 2>/dev/null | wc -l)
    TOTAL_DELETED=$((TOTAL_DELETED + COUNT))
    echo "  删除：${COUNT} 个文件" >> "$CLEANUP_LOG"
fi

# ---- 8. 清理本清理脚本的日志（保留 90 天）----
echo ">>> 清理清理日志本身（保留 90 天）..." >> "$CLEANUP_LOG"
COUNT=0
if [ -f "$CLEANUP_LOG" ]; then
    COUNT=$(find "$(dirname "$CLEANUP_LOG")" -name "log-cleanup.log" -mtime +90 -type f -delete -print 2>/dev/null | wc -l)
fi
echo "  删除：${COUNT} 个文件" >> "$CLEANUP_LOG"

# ---- 9. 统计 ----
echo "" >> "$CLEANUP_LOG"
echo ">>> 当前日志统计：" >> "$CLEANUP_LOG"
LOG_COUNT=$(find "$HERMES_HOME/logs" -name "*.log" -type f 2>/dev/null | wc -l)
LOG_SIZE=$(du -sh "$HERMES_HOME/logs" 2>/dev/null | cut -f1)
SESSION_COUNT=$(find "$HERMES_HOME/sessions" -name "*.json" -type f 2>/dev/null | wc -l)
SESSION_SIZE=$(du -sh "$HERMES_HOME/sessions" 2>/dev/null | cut -f1)
echo "  Hermes 日志：${LOG_COUNT} 个文件（${LOG_SIZE:-0}）" >> "$CLEANUP_LOG"
echo "  会话记录：${SESSION_COUNT} 个文件（${SESSION_SIZE:-0}）" >> "$CLEANUP_LOG"
DISK_USED=$(df -h / | tail -1 | awk '{print $5}')
echo "  磁盘使用率：${DISK_USED}" >> "$CLEANUP_LOG"

echo "" >> "$CLEANUP_LOG"
echo "[$(date '+%Y-%m-%d %H:%M:%S')] 清理完成，共删除 ${TOTAL_DELETED} 个文件" >> "$CLEANUP_LOG"
echo "================================================" >> "$CLEANUP_LOG"

# 输出到 stdout（cron 日志可见）
echo "[$(date '+%Y-%m-%d %H:%M:%S')] 日志清理完成：删除 ${TOTAL_DELETED} 个文件，压缩 ${COMPRESSED} 个"
