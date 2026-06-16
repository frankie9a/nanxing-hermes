#!/bin/bash
# Moon Bridge 守护脚本 — 每 N 秒检查进程，不在则自动拉起
# 用法：crontab 定时调用，如 */2 * * * * /path/to/moon-bridge-watchdog.sh > /dev/null 2>&1

MOON_BRIDGE_BIN="${MOON_BRIDGE_BIN:-/usr/local/bin/moon-bridge}"
MOON_BRIDGE_CONFIG="${MOON_BRIDGE_CONFIG:-/root/.moon-bridge/config.yml}"
MOON_BRIDGE_LOG="${MOON_BRIDGE_LOG:-/var/log/moon-bridge.log}"
WATCHDOG_LOG="${WATCHDOG_LOG:-/var/log/moon-bridge-watchdog.log}"

if ! pgrep -f "moon-bridge.*config" > /dev/null 2>&1; then
    nohup "$MOON_BRIDGE_BIN" -config "$MOON_BRIDGE_CONFIG" >> "$MOON_BRIDGE_LOG" 2>&1 &
    echo "$(date '+%Y-%m-%d %H:%M:%S'): moon-bridge started" >> "$WATCHDOG_LOG"
fi
