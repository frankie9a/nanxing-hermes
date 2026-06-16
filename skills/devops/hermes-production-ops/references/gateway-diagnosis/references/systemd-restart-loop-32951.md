# systemd Restart Loop (#32951) — 根治方案

## 官方确认

GitHub Issue [#32951](https://github.com/NousResearch/hermes-agent/issues/32951) (2026-05-27, open):
> "Avoid systemd gateway restart/takeover loops from Restart=always + --replace"

**根因**：`systemd Restart=always` + `hermes gateway run --replace` 组合触发无限重启循环。当另一个 ggateway runner 出现时，systemd 将 `--replace` 的 SIGTERM 视为进程需要重启的信号 → 新旧进程竞争 → 死循环。

## 微光复现路径（2026-06-09）

1. 系统级 `hermes.service` + 用户级 `hermes-gateway.service` 双 service 并存
2. 用户级 service 使用 `Restart=always` + `ExecStart=... gateway run --replace`
3. gateway 运行 5-10 分钟后 `asyncio.run` 返回 `success=false` → 退出
4. systemd 用 `Restart=always` 立即拉起 → 新进程带 `--replace` → 循环
5. 累积 2127 次重启，日志签名：`Shutdown context: signal=SIGTERM under_systemd=yes parent_pid=1 parent_name=systemd`

## 解决方案

### 方案 A：systemd 绕过（已部署微光）
```
systemctl mask hermes.service
systemctl --user mask hermes-gateway.service
nohup hermes gateway run > /var/log/hermes-direct.log 2>&1 &
```
配合简单 watchdog 脚本（见 `scripts/hermes-watchdog-simple.sh`），每 30 秒检查 PID，死了才拉。

### 方案 B：systemd 修正（官方推荐，待 v0.17 修复）
```ini
[Service]
Restart=on-failure        # 非 always
ExecStart=hermes gateway run  # 无 --replace
```
RestartMaxDelaySec / RestartSteps 移除。

## 验证方法

```bash
# 确认无重启循环：PID 保持 30 分钟不变
pgrep -f "hermes.*gateway"
# 确认飞书连接
grep -c "connected to wss" /var/log/hermes-direct.log
```
