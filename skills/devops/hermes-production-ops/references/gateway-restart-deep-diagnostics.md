# Gateway 重启风暴深度诊断（2026-06-08 微光实战）

## 四重根因（按杀伤力排序）

### 1. 微信平台 rate limit → gateway crash → systemd 重启循环

微信 iLink API 对用户 `o9cq808v` 限流，4 次重试后 gateway 退出 code=1，systemd `Restart=on-failure` 重启。

日志特征：
```
WARNING gateway.platforms.weixin: [Weixin] rate limited for o9cq808v
ERROR gateway.platforms.weixin: [Weixin] send failed … rate limited
WARNING gateway.run: Shutdown context: signal=SIGTERM under_systemd=yes
```

修复：`weixin.enabled: false`

### 2. state.db 积压消息在配置禁用后仍触发重启

即使 config 中 `weixin.enabled: false`，旧 state.db 中积压的待发消息仍在 gateway 启动后重试。**仅改配置不够。**

修复步骤：
```bash
systemctl stop hermes.service
cp /root/.hermes/state.db* /root/.hermes/backups/  # 备份
rm -f /root/.hermes/state.db*
systemctl start hermes.service
```

### 3. config-guard cron 自动回滚旧 golden

每小时触发，检测配置漂移 → 回滚到旧 golden（含 `weixin.enabled: true`）→ 重新进入微信 crash 循环。

**陷阱**：config-guard 读 `/root/.hermes/backups/golden-config.yaml`，不是 `/root/.hermes/config.yaml.golden`。两个路径不同。

修复：删除 config-guard cron + 同步 golden 到正确路径。

### 4. user 级 + system 级 hermes 服务冲突

`systemctl --user restart hermes-gateway` 与 `systemctl restart hermes.service` 同时存在 → `--replace` ping-pong。

修复：`systemctl --user mask hermes-gateway`

## 诊断命令链

```bash
# 1. 确认重启频率
journalctl -u hermes.service --no-pager --since "5 min ago" | grep -c Started

# 2. 找触发源
journalctl -u hermes.service --no-pager --since "10 min ago" | grep -B3 "Shutdown context"

# 3. 检查微信
tail -20 /root/.hermes/logs/errors.log | grep weixin

# 4. 检查 cron
cat /root/.hermes/cron/jobs.json | python3 -m json.tool | grep -A3 "config-guard\|symlink"

# 5. 检查双服务
systemctl list-units --type=service | grep hermes
systemctl --user list-units --type=service | grep hermes
```

## 核爆式修复（当逐项排查无效时）

```bash
# 停一切
systemctl stop hermes.service
systemctl --user stop hermes-gateway 2>/dev/null
systemctl --user mask hermes-gateway 2>/dev/null

# 杀残留（注意：不要用 pkill -f hermes，会炸 SSH）
for pid in $(pgrep -f "hermes_env.*gateway\|hermes_cli"); do kill -9 $pid; done

# 清状态
rm -f /root/.hermes/state.db* /root/.hermes/gateway.*
echo "{}" > /root/.hermes/sessions/sessions.json

# 禁 weixin + 同步 golden
sed -i '/weixin:/,/enabled:/s/enabled: true/enabled: false/' /root/.hermes/config.yaml
cp /root/.hermes/config.yaml /root/.hermes/backups/golden-config.yaml

# 清 cron
echo '{"jobs":[],"updated_at":"2026-06-08"}' > /root/.hermes/cron/jobs.json
sed -i '/hermes/d' /etc/crontab

# 启动
systemctl start hermes.service
```
