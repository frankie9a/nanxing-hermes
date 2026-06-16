#!/bin/bash
# 微光 Hermes 进程守护 — 绕过 systemd Restart=always bug (#32951)
# 每 30 秒检查一次，进程死了就拉，不死不动
# 部署方式：nohup /path/to/hermes-watchdog-simple.sh > /dev/null 2>&1 &
# 持久化：添加到 crontab @reboot

LOG="/var/log/hermes-watchdog.log"
CMD="/root/hermes_env_v0.14/bin/hermes gateway run"
LOGFILE="/var/log/hermes-direct.log"

while true; do
    if ! pgrep -f "hermes.*gateway run" > /dev/null; then
        echo "[$(date)] hermes 不在，启动..." >> "$LOG"
        nohup $CMD >> "$LOGFILE" 2>&1 &
        sleep 5
    fi
    sleep 30
done
