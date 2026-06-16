# Hermes v0.16 消息平台三层自动发现机制（2026-06-08 微光事故）

## 事故背景

微光服务器（新加坡）在 2026-06-08 遭遇了持续数小时的微信 rate limit → Gateway exit 1 → systemd 无限重启循环。运维人员（南星）多次修改 `config.yaml` 删除微信配置，但每次 Gateway 重启后微信又"复活"了。

## 根因：三层自动发现

Hermes v0.16 的消息平台启用不再仅依赖 `config.yaml` 中的 `platform_toolsets`。Gateway 启动时通过**三层机制**自动发现平台：

```
Hermes Gateway 启动
  ├─ ① 扫描 ~/.hermes/<platform>/accounts/*.json
  │      → 发现凭据 → 连接平台
  │     微光案例：/root/.hermes/weixin/accounts/151fbef3f7da@im.bot.json
  │
  ├─ ② 读取 .env 中的平台凭据
  │      → 自动重建 accounts 目录（如果 ① 被删除）
  │     微光案例：WEIXIN_TOKEN、WEIXIN_ACCOUNT_ID、WEIXIN_HOME_CHANNEL
  │
  └─ ③ 读取 config.yaml 中的 platform_toolsets.<platform>
          → 作为"最后确认"
```

**关键教训**：只改 ③（config.yaml）而 ①② 仍在运作 → 平台复活 → 无限重启。

## 微光事故完整根因链

```
微信 rate limit o9cq808v
  → Gateway exit 1
    → systemd Restart=on-failure (10秒)
      → 重启后发现 ① /root/.hermes/weixin/accounts/*.json
      → 连接到微信
        → 又 rate limit
          → ...无限循环（每 5 分钟重启一次）

同时：
  config-guard.py 检测到 config 变更
  → 从 /root/.hermes/backups/golden-config.yaml 恢复
    → 旧 golden 仍有微信
      → 重置了运维人员手动删除的 config.yaml 微信配置
```

## 彻底禁用流程（四步法）

以微信为例：

```bash
# Step 0: 停服务
systemctl stop hermes

# Step 1: 删除 accounts 目录（堵死 ①）
rm -rf /root/.hermes/weixin/

# Step 2: 清理 .env 凭据（堵死 ②）
sed -i '/WEIXIN_/d' /root/.hermes/.env
sed -i '/# Weixin/d' /root/.hermes/.env

# Step 3: 修改 config.yaml（堵死 ③）
python3 -c "
import yaml
c = yaml.safe_load(open('/root/.hermes/config.yaml'))
c['platform_toolsets'].pop('weixin', None)
yaml.dump(c, open('/root/.hermes/config.yaml', 'w'), default_flow_style=False, allow_unicode=True)
"

# Step 4: 同步 golden config + 禁用 config-guard
cp /root/.hermes/config.yaml /root/.hermes/config.yaml.golden
cp /root/.hermes/config.yaml /root/.hermes/backups/golden-config.yaml
mv /root/.hermes/scripts/config-guard.py /root/.hermes/scripts/config-guard.py.disabled

# 启动验证
systemctl start hermes
ls /root/.hermes/weixin/ 2>/dev/null && echo "⚠️ 复活!" || echo "✓ 已清除"
```

## 通用化模板

| 平台 | accounts 目录 | .env 前缀 | config 键 |
|------|-------------|----------|-----------|
| 微信 | `/root/.hermes/weixin/` | `WEIXIN_*` | `platform_toolsets.weixin` |
| 飞书 | `/root/.hermes/lark/` | `FEISHU_*` | `platform_toolsets.feishu` |
| 企微 | `/root/.hermes/wecom/` | `WECOM_*` | `platform_toolsets.wecom` |
| Telegram | `/root/.hermes/telegram/` | `TELEGRAM_*` | `platform_toolsets.telegram` |

## 验证清单

| 检查项 | 命令 | 期望 |
|--------|------|------|
| accounts 目录 | `ls /root/.hermes/weixin/` | 不存在或仅 .disabled 备份 |
| .env 凭据 | `grep -ci weixin /root/.hermes/.env` | 0 |
| config.yaml | `grep -c weixin /root/.hermes/config.yaml` | 0 |
| golden 1 | `grep -c weixin /root/.hermes/config.yaml.golden` | 0 |
| golden 2 | `grep -c weixin /root/.hermes/backups/golden-config.yaml` | 0 |
| config-guard | `ls /root/.hermes/scripts/config-guard.py` | 不存在（仅 .disabled） |
| 重启循环 | `journalctl -u hermes --since "5 min ago" \| grep -c Stopped` | 0 |

## 防御：systemd 重启熔断

即使三层发现都没堵住，以下 systemd 配置可作为**最后防线**：

```ini
# /etc/systemd/system/hermes.service.d/restart-budget.conf
[Service]
StartLimitBurst=3
StartLimitIntervalSec=300
RestartSec=30
```

含义：5 分钟内最多 3 次重启，超过则 systemd 停止自动重启。
