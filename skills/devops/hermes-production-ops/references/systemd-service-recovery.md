# Systemd 服务文件消失 — 恢复流程

> 场景：`systemctl status hermes` 返回 `loaded: not-found (Reason: Unit hermes.service not found.)`，进程不存在，但 Hermes 目录和数据完整。

## 症状

| 现象 | 值 |
|------|-----|
| `systemctl is-active hermes` | `failed` |
| `systemctl status hermes` | `loaded: not-found` |
| `/etc/systemd/system/hermes.service` | 不存在 |
| `ps aux \| grep hermes` | 无进程 |
| Hermes 数据目录 | 完整（config.yaml, skills/, sessions/ 都在） |

## 恢复三步法

### Step 1：找到备份服务文件

```bash
ls -lt /etc/systemd/system/hermes.service.bak.*
```

最新备份即为上次有效配置。微光实战案例：备份文件 `hermes.service.bak.20260514_172648` 存在且内容完整。

### Step 2：验证备份中的路径（关键 Pitfall）

**不能直接照搬备份**。服务文件可能引用已不存在的路径：

```bash
# 查备份中 ExecStart 的路径
grep ExecStart /etc/systemd/system/hermes.service.bak.*

# 验证该路径是否有效
which hermes                                    # 当前 CLI 位置
file $(which hermes)                            # 确认是否符号链接
python3 -c "import sys; print(sys.executable)"  # 当前 Python 路径
```

微光实战案例：
- 备份中 `ExecStart` 指向 `/root/.hermes/hermes-agent/venv/bin/python`（**已不存在**）
- 实际 Hermes binary 在 `/usr/local/bin/hermes` → `/root/hermes_env/bin/hermes`
- 修正为 `/usr/local/bin/hermes gateway`

### Step 3：重建服务文件

```bash
# 用修正后的路径写入（单引号 heredoc 防止 $ 解析）
cat << 'SVC' | ssh root@<host> "cat > /etc/systemd/system/hermes.service"
[Unit]
Description=Hermes Gateway v0.14.0
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=root
WorkingDirectory=/root/.hermes
Environment="PATH=/root/hermes_env/bin:..."
Environment=HERMES_HOME=/root/.hermes
ExecStart=/usr/local/bin/hermes gateway
Restart=on-failure
RestartSec=10
TimeoutStopSec=210        # 必须 >= drain_timeout + 30s
KillMode=mixed

[Install]
WantedBy=multi-user.target
SVC

# 重载并启动（需要 sudo）
sudo ssh root@<host> "systemctl daemon-reload && systemctl start hermes"
```

### Step 4：验证

```bash
# 服务状态
ssh root@<host> "systemctl status hermes --no-pager"

# 飞书重连
ssh root@<host> "tail -5 /root/.hermes/logs/gateway.log | grep -i 'feishu.*connected'"
```

## 常见 Pitfall

### TimeoutStopSec ≤ drain_timeout

Hermes v0.14 默认 `agent.restart_drain_timeout=180`，systemd `TimeoutStopSec` 必须 ≥ 210s。否则 systemd 会在 gateway 完成 drain 前 SIGKILL，报 warning：

```
WARNING gateway.run: Stale systemd unit detected: hermes.service has TimeoutStopSec=120s but drain_timeout=180s
```

修复：`sudo sed -i 's/TimeoutStopSec=120/TimeoutStopSec=210/' /etc/systemd/system/hermes.service`

### sudo ssh 鉴权

从南星远程操作微光时，`ssh root@<host> "systemctl daemon-reload"` 可能报 `Interactive authentication required`。需要：

```bash
sudo ssh root@<host> "systemctl daemon-reload && systemctl start hermes"
```

### hermes-restarter.py 残留

如果备份或历史配置中提到 `hermes-restarter.py`（微光 v0.14.0 早期使用过），直接改用 systemd 的 `Restart=on-failure`，不再需要 restarter 脚本。确保 cron 中没有旧 restarter 任务。

## 与双实例故障的区别

| | 本场景 | 双实例故障 |
|------|--------|-----------|
| systemd 状态 | `loaded: not-found` | `loaded: loaded`, `active: failed` |
| 服务文件 | 被删除 | 存在 |
| SSH | 通常可达 | 可能超时 |
| 恢复 | 重建文件 + start | 需要先清理僵尸进程 |
| 危急性 | 中（SSH 可达，数据完整） | 高（可能需要云控制台硬重启） |

## 微光实战记录

- **日期**：2026-06-08
- **挂机时长**：5月25日 ~ 6月8日（约 2 周）
- **根因**：systemd 服务文件被删除（原因不明，可能在 5月25日 kill 操作时连带移除）
- **Hermes 版本**：v0.14.0
- **Binary 路径**：`/usr/local/bin/hermes` → `/root/hermes_env/bin/hermes`
- **备份文件**：`/etc/systemd/system/hermes.service.bak.20260514_172648`
- **恢复耗时**：~3 分钟（含路径验证 + 重建 + 启动 + TimeoutStopSec 修复）
- **验证结果**：飞书 WSS connected ✓，企微 connected ✓，2 platforms, 11 channel targets
