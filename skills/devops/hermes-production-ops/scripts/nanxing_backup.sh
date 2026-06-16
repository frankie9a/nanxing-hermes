#!/bin/bash
# Hermes 准生产环境日常备份脚本
set -euo pipefail

HERMES_HOME="/home/agentuser/.hermes"
BACKUP_BASE="$HERMES_HOME/backup"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_DIR="$BACKUP_BASE/auto_$TIMESTAMP"
RETENTION_DAYS=30

mkdir -p "$BACKUP_DIR"

echo "[南星备份] 开始备份: $TIMESTAMP"

# 1. 核心配置文件
cp "$HERMES_HOME/config.yaml" "$BACKUP_DIR/" 2>/dev/null && echo "  ✅ config.yaml" || echo "  ❌ config.yaml 失败"
cp "$HERMES_HOME/.env" "$BACKUP_DIR/" 2>/dev/null && echo "  ✅ .env" || echo "  ⚠️  .env 不存在"
cp "$HERMES_HOME/auth.json" "$BACKUP_DIR/" 2>/dev/null && echo "  ✅ auth.json" || echo "  ⚠️  auth.json 不存在"

# 2. Skills 目录
cp -r "$HERMES_HOME/skills" "$BACKUP_DIR/" 2>/dev/null && echo "  ✅ skills/" || echo "  ❌ skills 失败"

# 3. 业务成果（plans、scripts、cron 输出等）
for dir in plans scripts cron output; do
    if [ -d "$HERMES_HOME/$dir" ]; then
        cp -r "$HERMES_HOME/$dir" "$BACKUP_DIR/" 2>/dev/null && echo "  ✅ $dir/" || echo "  ⚠️  $dir 备份部分失败"
    fi
done

# 4. 会话数据库（如果存在）
if [ -f "$HERMES_HOME/sessions.db" ]; then
    cp "$HERMES_HOME/sessions.db" "$BACKUP_DIR/" 2>/dev/null && echo "  ✅ sessions.db" || echo "  ⚠️  sessions.db 备份失败"
fi

# 5. 生成备份清单
cd "$BACKUP_DIR"
find . -type f > MANIFEST.txt
echo "[南星备份] 备份完成: $BACKUP_DIR"
du -sh "$BACKUP_DIR"

# 6. 清理超过保留期的旧备份
OLD_BACKUPS=$(find "$BACKUP_BASE" -maxdepth 1 -type d -name "auto_*" -mtime +$RETENTION_DAYS)
if [ -n "$OLD_BACKUPS" ]; then
    echo "[南星备份] 清理超过 ${RETENTION_DAYS}天的旧备份:"
    echo "$OLD_BACKUPS" | while read d; do
        rm -rf "$d"
        echo "  🗑️  $(basename $d)"
    done
fi

# 7. 统计当前备份占用空间
TOTAL_SIZE=$(du -sh "$BACKUP_BASE" | awk '{print $1}')
BACKUP_COUNT=$(find "$BACKUP_BASE" -maxdepth 1 -type d -name "auto_*" | wc -l)
echo "[南星备份] 当前共 ${BACKUP_COUNT} 个自动备份，总占用: ${TOTAL_SIZE}"