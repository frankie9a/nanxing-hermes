# 旧版本安全清理步骤清单

## 前提条件

- [ ] 已完成当日自动备份（`bash ~/.hermes/scripts/nanxing_backup.sh`）
- [ ] 已获得用户（老唐）确认
- [ ] 非业务高峰期（建议凌晨 3:00-5:00）

## 执行步骤

### Step 1: 确认当前版本状态

```bash
# CLI 入口
ls -la ~/.local/bin/hermes
hermes --version

# Gateway 进程
ps aux | grep hermes | grep -v grep
GATEWAY_PID=$(pgrep -f "hermes_cli.main gateway run" | head -1)
readlink -f "/proc/$GATEWAY_PID/exe"

# 所有版本目录
ls -d ~/.hermes/hermes-agent* 2>/dev/null
```

### Step 2: 三重安全校验

```bash
#!/bin/bash
set -euo pipefail
USER_HOME="/home/agentuser"

# 校验 1: Gateway 运行在 v0.14.0
GATEWAY_PID=$(pgrep -f "hermes_cli.main gateway run" | head -1 || true)
if [ -n "$GATEWAY_PID" ]; then
    GATEWAY_EXE=$(readlink -f "/proc/$GATEWAY_PID/exe" 2>/dev/null || echo "unknown")
    if echo "$GATEWAY_EXE" | grep -q "hermes-agent-v0.14.0"; then
        echo "[PASS] Gateway runs v0.14.0 (PID=$GATEWAY_PID)"
    else
        echo "[FAIL] Gateway not on v0.14.0: $GATEWAY_EXE"
        exit 1
    fi
fi

# 校验 2: CLI 入口指向 v0.14.0
CLI_LINK=$(readlink -f "$USER_HOME/.local/bin/hermes" 2>/dev/null || echo "missing")
if echo "$CLI_LINK" | grep -q "hermes-agent-v0.14.0"; then
    echo "[PASS] CLI points to v0.14.0"
else
    echo "[FAIL] CLI not pointing to v0.14.0: $CLI_LINK"
    exit 1
fi

# 校验 3: 旧目录无进程占用
OLD_DIRS=("$USER_HOME/.hermes/hermes-agent" "$USER_HOME/.hermes/hermes-agent-v0.12.0" "$USER_HOME/.hermes/hermes-agent-v2026.4.30")
for dir in "${OLD_DIRS[@]}"; do
    if [ -e "$dir" ] && lsof +D "$dir" 2>/dev/null | grep -q .; then
        echo "[FAIL] Directory in use: $dir"
        exit 1
    fi
done
echo "[PASS] No process holding old directories"
```

### Step 3: 执行清理

```bash
# 先备份 v0.10.0 源码的 skills
BACKUP_DIR="$HOME/.hermes/backup_hermes-agent_v0.10.0_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BACKUP_DIR"
cp -r ~/.hermes/hermes-agent/skills "$BACKUP_DIR/" 2>/dev/null || true
cp ~/.hermes/hermes-agent/pyproject.toml "$BACKUP_DIR/" 2>/dev/null || true
echo "Skills backed up to $BACKUP_DIR"

# 执行删除
rm -rf ~/.hermes/hermes-agent
rm -rf ~/.hermes/hermes-agent-v0.12.0
rm -rf ~/.hermes/hermes-agent-v2026.4.30

# 验证
ls -d ~/.hermes/hermes-agent* 2>/dev/null || echo "Old directories removed"
```

### Step 4: 服务验证

```bash
# 确认 Gateway 仍然正常运行
systemctl is-active hermes-nanxing

# 发送测试消息（通过飞书）
# 如果飞书回复正常，则清理成功
```

## 回滚方案

如果清理后发现问题：
1. 从备份恢复 skills：`cp -r $BACKUP_DIR/skills ~/.hermes/`
2. 如果 Gateway 崩溃，使用 systemd 重启：`sudo systemctl restart hermes-nanxing`
3. 如果需要回退到旧版本，调整 CLI 软链接指向旧版本

## 历史记录

- 2026-05-26: 首次执行，删除 v0.10.0 源码、v0.12.0、v2026.4.30 软链接
