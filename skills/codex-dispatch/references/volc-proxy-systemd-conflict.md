# volc_proxy 双 systemd 实例冲突诊断

## 症候

- volc_proxy 进程被反复 kill/restart
- 端口 8791 被多个进程争抢
- `ps aux | grep volc_proxy` 看到 PIDs 快速变化
- cc-connect 报 `stream disconnected` 或 `401 Unauthorized`

## 根因

同时存在两个 systemd service 管理 volc_proxy，用不同 key：
1. **系统级** `volc_proxy.service`（`/etc/systemd/system/`，`Restart=always`）— 可能用旧 key
2. **用户级** `volc-proxy.service`（`~/.config/systemd/user/`，`Restart=always`）— 可能用不同 key

两者都试图绑定 8791 端口 → 后启动的失败 → Restart=always → 其中一个不断重启循环。

## 诊断

```bash
# 1. 检查所有 volc_proxy 相关服务
systemctl list-units --all | grep volc
systemctl --user list-units --all | grep volc

# 2. 检查进程重启频率
ps aux | grep volc_proxy  # 看 PID 是否快速变化

# 3. 检查服务文件
cat /etc/systemd/system/volc_proxy.service
cat ~/.config/systemd/user/volc-proxy.service
```

## 修复

```bash
# 1. 停掉用户级服务
systemctl --user stop volc-proxy.service
systemctl --user mask volc-proxy.service

# 2. 确保系统级服务使用正确 key
# 编辑 /etc/systemd/system/volc_proxy.service
# Environment=ARK_API_KEY=<deepseek_key>

# 3. 重启
sudo systemctl daemon-reload
sudo systemctl restart volc_proxy.service

# 4. 验证
curl -s http://127.0.0.1:8791/models
```

## 类案：gateway watchdog + systemd 冲突

相同模式也出现在 Hermes Gateway：
- Cron `gateway-watchdog.sh` 用 `nohup hermes gateway run` 手动启动
- Systemd `hermes-gateway.service` 有 `Restart=always`
- 手动进程占用飞书/微信 token → systemd 实例启动冲突 → exit 0 → 无限重启

修复：watchdog 改为 `systemctl --user restart` 而非 `nohup`。
详见 `hermes-production-ops/references/gateway-watchdog-cron-systemd-conflict.md`。
