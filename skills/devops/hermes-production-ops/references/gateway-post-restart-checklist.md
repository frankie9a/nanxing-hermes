# Gateway 重启后验证清单

## 触发条件

- `systemctl restart hermes-gateway`
- 配置变更后重启
- 版本升级后重启
- 异常崩溃后自动重启

## 验证步骤

### 1. 进程确认
```bash
# 单实例检查
pgrep -c -f "hermes_cli.main gateway"  # 应为 1
ps aux | grep hermes | grep -v grep
```

### 2. systemd 状态
```bash
systemctl --user is-active hermes-gateway.service  # 应为 active
systemctl --user status hermes-gateway.service --no-pager -l | head -15
```

### 3. 模型配置确认
```bash
grep -A2 "^model:" ~/.hermes/config.yaml
grep -A5 "fallback_providers:" ~/.hermes/config.yaml
```

### 4. ⚠️ 依赖服务恢复（关键）
**Gateway 重启会导致 claude-to-im daemon 停止。必须手动恢复。**

```bash
# 检查 nansing-mode 状态
bash ~/.local/bin/nansing-mode status

# 按需恢复
bash ~/.local/bin/nansing-mode remote   # 飞书端 Codex 可用
# 或
bash ~/.local/bin/nansing-mode local    # VS Code SSH 直连
```

### 5. 旧版本残留检查
```bash
# 只应保留当前版本目录
ls -d ~/.hermes/hermes-agent-v* 2>/dev/null
# 应仅显示 v0.14.0

# 检查 /tmp 残留
ls /tmp/hermes-* 2>/dev/null | wc -l  # 数量应稳定不增长
```

### 6. 端到端测试
```bash
# 发送测试消息确认飞书通道正常
# （通过飞书端发送一条简单消息，确认南星能回复）
```

## 常见问题

| 现象 | 根因 | 修复 |
|------|------|------|
| claude-to-im 停止 | Gateway 重启时 daemon 被连带终止 | `nansing-mode remote` |
| 飞书端 Codex 不可用 | 同上 | 同上 |
| 双实例竞争（历史） | 旧版本进程未清理 | 删旧目录 + 杀旧进程 |
| systemd stale 状态 | 旧服务文件残留 not-found | `systemctl reset-failed` |
