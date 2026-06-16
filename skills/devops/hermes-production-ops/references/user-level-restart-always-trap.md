# 用户级 systemd 服务：隐藏重启源

> 2026-06-09 微光 2127 次重启终极根因
>
> GitHub 官方确认：[#32951](https://github.com/NousResearch/hermes-agent/issues/32951) — `Restart=always + --replace` 组合 unsafe，open 至今

## 症状

- 系统级 `hermes.service` 已设 `Restart=no`
- 所有 cron 无触发器
- 所有 watchdog 脚本已禁用
- `Restart=always` 的 `--replace` 已被移除
- **但 Gateway 仍然每 5-10 分钟重启一次**
- `journalctl -u hermes` 不断出现 `systemd[1]: Started hermes.service`

## 根因

存在一个**用户级** systemd 服务，完全独立于系统级：

```bash
# 你改的是这个（系统级）
/etc/systemd/system/hermes.service → Restart=no ✅

# 但重启源是这个（用户级）——你没看到！
~/.config/systemd/user/hermes-gateway.service → Restart=always ❌
```

用户级服务特征：
- `Restart=always` — 无论 exit code 为何，永远重启
- `RestartSec=5` — 5 秒间隔
- `RestartForceExitStatus=75`
- `--replace` 标志仍在

**为什么你看不到它**：`systemctl status hermes` 只显示系统级。用户级需 `systemctl --user status hermes-gateway`。

## 诊断命令

```bash
# 1. 列出所有 hermes 相关服务（包括用户级）
systemctl list-units --all | grep -i hermes
systemctl --user list-units --all 2>/dev/null | grep -i hermes

# 2. 检查用户级服务配置
systemctl --user cat hermes-gateway.service 2>/dev/null
cat ~/.config/systemd/user/hermes-gateway.service 2>/dev/null

# 3. 确认哪个是真正的重启源
# 看 journal 中 Started 事件的前缀：
# systemd[1] → 系统级（PID 1 的 systemd）
# systemd[UID] → 用户级
```

## 修复

```bash
# 彻底停用并禁用用户级
systemctl --user stop hermes-gateway.service
systemctl --user disable hermes-gateway.service
# 验证
systemctl --user is-active hermes-gateway.service  # → inactive
```

## 终极兜底：绕过 systemd 手动启动

当 systemd 两层都在作妖时，直接手动启动：

```bash
systemctl stop hermes
systemctl mask hermes  # 彻底禁止 systemd 参与
nohup /path/to/hermes gateway run > /var/log/hermes.log 2>&1 &
```

配合轻量进程守护（每 30s 检查 PID）：

```bash
*/1 * * * * pgrep -f "hermes gateway run" || nohup /path/to/hermes gateway run >> /var/log/hermes.log 2>&1 &
```

## 版本降级参考（v0.16 → v0.14）

南星 v0.14 已验证稳定（无重启循环）。降级步骤：

```bash
# 1. 安装 v0.14
python3 -m venv /root/hermes_env_v0.14
/root/hermes_env_v0.14/bin/pip install hermes-agent==0.14.0 lark-oapi

# 2. 迁移业务资产（不改动 /root/.hermes/ 下的 skills/config/env）
cp /root/.hermes/config.yaml /root/.hermes/config.yaml.v0.16-backup

# 3. 清理问题资产
# - 12GB sessions（可能是 v0.16 不稳的诱因）
# - corrupt config 备份
# - 用户级 systemd unit

# 4. 更新 systemd（仅系统级，Restart=no，无 --replace）
# ExecStart=/root/hermes_env_v0.14/bin/hermes gateway run
# Restart=no
```

**关键原则**：降级只换引擎（venv），不动业务资产（`/root/.hermes/skills/`、`config.yaml`、`.env`、`memories/`）。
