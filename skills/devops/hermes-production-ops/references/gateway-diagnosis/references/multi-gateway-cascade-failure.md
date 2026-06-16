# 微光多 Gateway 实例级联故障

## 诊断（2026-06-08 实战）

### 症状

- 微光 Hermes 频繁重启（restart counter 持续增长）
- SSH 连接时通时断
- `systemctl status hermes.service` 显示 `activating (auto-restart)`
- 服务器 CPU 飙升（128% openclaw-gateway）

### 根因：四层冲突

```
Layer 1: 手动进程    gateway run --replace (PID A)
Layer 2: systemd      hermes.service (disabled 但 auto-restart)
Layer 3: openclaw     openclaw-gateway.service (128% CPU 重试)
Layer 4: cron/脚本    hermes-symlink-monitor.sh → systemctl --user restart
                     nanxing-health-check cron 每5分钟触发
```

每层都在抢同一端口 → 重启风暴。

### 修复流程

```bash
# 1. 停冲突的 openclaw-gateway（最高 CPU）
kill -9 $(pgrep -f openclaw-gateway)

# 2. 杀 symlink-monitor 及其触发的 systemctl 进程
kill -9 $(pgrep -f hermes-symlink-monitor)
kill -9 $(pgrep -f "systemctl.*hermes-gateway")

# 3. 彻底停 + mask system hermes.service
systemctl stop hermes.service
systemctl mask hermes.service  # mask 比 disable 更强：禁止手动和自动启动

# 4. 确认只剩一个 gateway 进程
ps aux | grep "hermes.*gateway" | grep -v grep
ss -tln | grep 18789  # v0.16 可能不绑定 HTTP 端口

# 5. 更新 service 文件 + 重启
# 修改 /etc/systemd/system/hermes.service 中的版本号和 ExecStart
systemctl daemon-reload
systemctl unmask hermes.service
systemctl enable hermes.service
systemctl start hermes.service

# 6. 清理 cron（如不再需要双向互保）
crontab -l | grep -v "nanxing-health-check" | crontab -
```

### v0.16 关键变化

- Gateway 不再绑定 HTTP 端口（18789），纯消息平台模式（飞书 WebSocket 直连）
- 端口 18789 为空是**正常现象**，不代表 gateway 未运行
- 验证 gateway 健康：`systemctl is-active hermes.service` + 查飞书连接日志

### 陷阱

- `systemctl start hermes.service` 可能超时挂死（gateway 初始化需要时间）→ 用后台模式 `systemctl start hermes.service &`
- 手动 `gateway run --replace` 进程与 systemd service 端口冲突 → 必须杀手动进程再用 systemd
- `hermes-symlink-monitor.sh` 触发 `systemctl --user restart` 可能与系统级 service 冲突 → 统一使用系统级 service
