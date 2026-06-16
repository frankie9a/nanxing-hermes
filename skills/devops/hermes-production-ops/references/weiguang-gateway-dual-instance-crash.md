# 微光服务器 Gateway 双实例故障 + SSH 假死诊断

## 触发场景

微光（新加坡 `101.32.247.135`）添加新 provider 配置 → 重启 gateway 时，旧进程未被正确 kill，新旧两实例抢占端口/资源，导致 gateway 假死 + 飞书失联 + SSH 连接超时。

## 症状

| 现象 | 值 |
|------|-----|
| `hermes` 进程 | 僵尸 `<defunct>` 状态 |
| `hermes chat` 子进程 | CPU 85%+，可能卡住 |
| SSH | `Connection timed out` |
| `uptime` | 正常（服务器本身未宕机） |
| systemd | `hermes.service` failed (timeout) |
| 飞书 | 完全失联 |

## 根因链

1. 添加新 provider → 需要重启 gateway
2. `pkill -f hermes` 未等待进程完全退出即启动新实例
3. 新旧 gateway 同时运行 → 资源冲突
4. 子进程（如 `hermes chat`）遗留，消耗 CPU
5. SSH daemon 受影响 → 远程不可控

## 恢复步骤

### 1. 云控制台硬重启（唯一可靠方式）

SSH 不可达时，没有其他入口。必须通过云平台网页控制台执行**强制重启**。

腾讯云：https://console.cloud.tencent.com/cvm → 新加坡区域 → 找到实例 → 强制重启

### 2. 重启后清理 + 恢复

```bash
# ① 验证 SSH 连通
ssh root@101.32.247.135 "echo ALIVE"

# ② 杀所有 hermes 残留
ssh root@101.32.247.135 "pkill -9 -f hermes; sleep 2"

# ③ 恢复 Golden Config（最近一次验证通过的备份）
ssh root@101.32.247.135 "cp /root/.hermes/config.yaml.golden.* /root/.hermes/config.yaml"

# ④ 启动 gateway（注意：微光是 user-level service）
ssh root@101.32.247.135 "systemctl --user reset-failed hermes-gateway && systemctl --user restart hermes-gateway"

# ⑤ 验证飞书重连
ssh root@101.32.247.135 "journalctl --user -u hermes-gateway --no-pager -n 5 | grep -i 'connected'"
```

### 3. 重新添加新 provider（如果需要）

飞书恢复后，在 Golden Config 基础上安全添加：
1. 备份当前 config
2. 用 `python3 -c "import yaml; ..."` 验证 YAML
3. 确保 `pkill -f hermes` 后 `sleep 3` + `ps aux | grep hermes | wc -l` 确认为 0
4. 再启动 gateway

## 预防

- **微光 gateway 是 user-level service**：`systemctl --user restart hermes-gateway`，不是 `systemctl restart`
- **重启前确认旧进程已退出**：`pkill -f hermes && sleep 3 && pgrep -f hermes | wc -l` 应输出 0
- **添加新 provider 前生成 Golden Config**：作为回退基线
- **配置变更后不要立即重启**：先 YAML 校验 + curl 测试连通性

## 与南星的区别

| | 南星 | 微光 |
|------|------|------|
| SSH 入口 | 本地 | 远程（新加坡） |
| Gateway 管理 | system-level `hermes-gateway.service` | **user-level** `hermes-gateway.service` |
| 重启命令 | `systemctl restart hermes-gateway` | `systemctl --user restart hermes-gateway` |
| 失控恢复 | 多路径（SSH/本地终端） | **仅云控制台硬重启** |
