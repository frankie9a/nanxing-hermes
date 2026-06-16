# v0.16 微信平台完全清除指南

> 收录日期：2026-06-09 | 来源：微光 v0.16.0 微信 rate limit → Gateway 重启风暴排障
> 关键教训：v0.16 引入平台自动发现，改 `config.yaml` 无法禁用微信

## 核心发现

Hermes v0.16 通过 **三层自动发现** 连接微信平台，只改 `config.yaml` 中 `platform_toolsets` 段无效：

```
Hermes Gateway 启动
  → ① 扫描 /root/.hermes/weixin/accounts/*.json → 发现凭据 → 连接微信
  → ② 读取 .env 中 WEIXIN_TOKEN/ACCOUNT_ID/HOME_CHANNEL → 自动重建 weixin 目录
  → ③ config-guard 检测 config 漂移 → 从 golden 恢复旧配置（含微信段）
```

### weixin/accounts/ 目录结构

```
/root/.hermes/weixin/accounts/
├── <account_id>.json           # 凭据（token, base_url, user_id）
├── <account_id>.sync.json      # 消息同步缓冲区（get_updates_buf）
└── <account_id>.context-tokens.json  # 上下文令牌
```

Gateway 启动时扫描此目录，发现任何 `.json` 凭据文件即自动连接微信。

## 症状

- Gateway 每 3-10 分钟重启一次
- `journalctl` 显示：`[Weixin] rate limited for o9cq808v; backing off 3.0s`
- 飞书端反复出现 "⚠️ Gateway shutting down"
- `grep weixin config.yaml` 返回空，但日志仍有微信连接

## 完整清除步骤（必须三层全清）

### Step 1：停止 Gateway

```bash
systemctl stop hermes
sleep 3
```

### Step 2：删除 weixin 目录（堵死 ①）

```bash
# 备份后删除
mv /root/.hermes/weixin /root/.hermes/weixin.disabled-$(date +%Y%m%d-%H%M%S)
# 或直接删除
rm -rf /root/.hermes/weixin
```

### Step 3：清理 .env 微信凭据（堵死 ②）

```bash
# 删除以下行：
#   WEIXIN_TOKEN=***
#   WEIXIN_ACCOUNT_ID=151fbef3f7da@im.bot
#   WEIXIN_HOME_CHANNEL=o9cq808v1jHPidyUqc77v7WgeIHM@im.wechat

# 安全方式：Python 精确删除
python3 << 'PYEOF'
lines = open("/root/.hermes/.env").readlines()
cleaned = [l for l in lines if "WEIXIN" not in l and "weixin" not in l.lower()]
open("/root/.hermes/.env", "w").writelines(cleaned)
print(f"{len(lines) - len(cleaned)} lines removed")
PYEOF
```

### Step 4：同步 golden config（堵死 ③）

```bash
# 确保两个 golden 文件都不含微信
cp /root/.hermes/config.yaml /root/.hermes/config.yaml.golden
cp /root/.hermes/config.yaml /root/.hermes/backups/golden-config.yaml

# 验证
grep -c weixin /root/.hermes/config.yaml.golden      # 期望 0
grep -c weixin /root/.hermes/backups/golden-config.yaml  # 期望 0
```

### Step 5：禁用 config-guard 自动回滚（短期）

```bash
# 重命名为 .disabled 后缀（保留脚本，停止执行）
mv /root/.hermes/scripts/config-guard.py \
   /root/.hermes/scripts/config-guard.py.disabled-$(date +%Y%m%d-%H%M%S)

# 或从 crontab 移除
crontab -l | grep -v config-guard | crontab -
```

### Step 6：清空微信消息积压

```bash
rm -f /root/.hermes/data/state.db
rm -f /root/.hermes/data/state.db-shm
rm -f /root/.hermes/data/state.db-wal
```

### Step 7：重启并验证

```bash
systemctl start hermes
sleep 5

# 验证无微信连接
journalctl -u hermes --no-pager --since "30 sec ago" | grep -ci weixin  # 期望 0
ls -d /root/.hermes/weixin* 2>/dev/null && echo "⚠️ 目录被重建!" || echo "✓"
```

## 验证清单

| 检查项 | 命令 | 期望 |
|--------|------|------|
| weixin 目录 | `ls -d /root/.hermes/weixin*` | 无（或仅 .disabled 备份） |
| .env 凭据 | `grep -i weixin /root/.hermes/.env` | 无 |
| config.yaml | `grep -i weixin /root/.hermes/config.yaml` | 0 |
| golden config | `grep -c weixin /root/.hermes/config.yaml.golden` | 0 |
| backups golden | `grep -c weixin /root/.hermes/backups/golden-config.yaml` | 0 |
| 日志 weixin | `journalctl -u hermes --since '5 min ago' \| grep -ci weixin` | 0 |
| 近 10 分钟重启 | `journalctl -u hermes --since '10 min ago' \| grep -c Stopped` | 0 |

## 附加：systemd 熔断

```bash
mkdir -p /etc/systemd/system/hermes.service.d
cat > /etc/systemd/system/hermes.service.d/restart-budget.conf << 'EOF'
[Service]
StartLimitBurst=3
StartLimitIntervalSec=300
RestartSec=30
EOF
systemctl daemon-reload
```

⚠️ `StartLimitIntervalSec` 键名在某些 systemd 版本中静默忽略（实际窗口仅 10s 系统默认值）。如遇此问题，尝试 `StartLimitInterval=300`（无 `Sec` 后缀）。

## 根因总结

v0.14 及之前：改 `config.yaml` 中 `platform_toolsets` 即可禁用平台。
v0.16+：平台通过目录扫描 + .env 自动发现，config.yaml 不再唯一控制入口。
