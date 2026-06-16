# Gateway Watchdog: cron+nohup 与 systemd 冲突诊断

> 最后更新: 2026-06-08 | 服务器: 微光 (101.32.247.135)

## 故障现象

- Gateway 频繁重启（systemd `Restart=always` 循环）
- `systemctl --user status hermes-gateway.service` 显示 `activating (auto-restart)`
- 重启计数器持续增长（可达 20+ 次/小时）
- 实际 gateway 进程正常工作（手动检查可用），但有多个进程竞争

## 根因：双重启动源

```
cron (*/5 * * * *) → gateway-watchdog.sh → nohup hermes gateway run --replace
                                              ↓
                                         占用飞书/微信 token (PID A)
                                              ↓
systemd (Restart=always) → hermes-gateway.service → hermes gateway run --replace
                                              ↓
                                   Feishu: "PID A already using app_id" → exit 0
                                   WeChat: "PID A already using token" → exit 0
                                              ↓
                                   Restart=always → 无限重启循环
```

**核心矛盾**：cron watchdog 用 `nohup` 手动启动占用平台 token → systemd 实例启动冲突 → exit 0 → Restart=always 重启 → 再冲突 → 无限循环。

## 诊断命令

```bash
# 1. 检查是否有多个 gateway 进程
ps aux | grep "hermes.*gateway" | grep -v grep

# 2. 检查 systemd 服务状态
systemctl --user status hermes-gateway.service

# 3. 检查日志确认冲突原因
journalctl --user -u hermes-gateway.service --no-pager -n 30

# 4. 确认 cron 任务
crontab -l | grep gateway-watchdog

# 5. 检查是哪个进程持有 token
journalctl --user -u hermes-gateway.service | grep "already using"
# 输出示例: "PID 743939" — 这就是手动启动的进程
```

### 典型日志

```
ERROR gateway.platforms.feishu: [Feishu] Another local Hermes gateway is already using this Feishu app_id (PID 743939)
ERROR gateway.platforms.base: [Weixin] Weixin bot token already in use (PID 743939)
ERROR gateway.run: Gateway hit a non-retryable startup conflict
ERROR gateway.run: Gateway exiting cleanly
```

## 修复方案

### 方案 A：watchdog 改为走 systemd（推荐，已实施）

修改 `/root/.hermes/scripts/gateway-watchdog.sh`，将 `start_gateway()` 函数从手动 `nohup` 改为 `systemctl --user restart`：

```bash
# ❌ 旧版（导致冲突）
start_gateway() {
    nohup /root/hermes_env/bin/hermes gateway run --replace >> "$GATEWAY_LOG" 2>&1 &
    # 手动记录 PID ...
}

# ✅ v2（走 systemd）
check_gateway() {
    if systemctl --user is-active hermes-gateway.service --quiet 2>/dev/null; then
        return 0
    fi
    return 1
}

restart_gateway() {
    systemctl --user restart hermes-gateway.service
}
```

### 方案 B：停止 cron watchdog，全靠 systemd

如果 systemd 的 `Restart=always` 已足够，可以直接移除 cron 任务：

```bash
crontab -e
# 删除或注释 gateway-watchdog 行
```

### 止血操作（紧急）

```bash
# 1. 停止 systemd 服务（暂停重启风暴）
systemctl --user stop hermes-gateway.service

# 2. 杀掉手动启动的进程
kill <PID>

# 3. 只通过 systemd 启动
systemctl --user start hermes-gateway.service

# 4. 验证只有 1 个进程
ps aux | grep "hermes.*gateway" | grep -v grep | wc -l
# 预期: 1
```

## 预防措施

1. **统一启动源**：gateway 只有一个启动方式（systemd 或 cron，不能两者同时）
2. **watchdog 走 systemd**：如保留 cron watchdog，必须通过 `systemctl` 操作
3. **验证脚本**：部署 watchdog 后，运行一次确保不会产生第二个进程
4. **监控重启计数**：如重启计数器 > 5/小时，触发告警

## 相关

- `hermes-production-ops` references: `dual-systemd-service-conflict.md`（系统级+用户级 systemd 冲突）
- 微光服务器 crontab: `*/5 * * * * /bin/bash /root/.hermes/scripts/gateway-watchdog.sh`
