# 南星可用性监控体系

## 架构

```
cron (每5分钟)
  └─ monitor.sh
       ├─ [前置] config 变更审计 (git commit)
       ├─ health_check.sh (6项检查)
       │    ├─ moon-bridge 监听 :8790
       │    ├─ 模型列表 API 可达
       │    ├─ Gateway 运行中
       │    ├─ 飞书 WebSocket 已连接
       │    ├─ 磁盘 >10%
       │    └─ 内存 >300M
       ├─ 异常时：飞书告警老唐 (lark-cli)
       ├─ 异常时：SSH 微光转发告警
       └─ 恢复正常：自动清除告警状态
```

## 防重复告警

- 告警状态文件 `/tmp/nanxing_alert_state` 记录上次告警时间戳
- 10 分钟内不重复告警
- 健康检查恢复后自动清除

## 关键文件

| 文件 | 用途 |
|------|------|
| `~/.hermes/scripts/monitor.sh` | 监控主脚本 |
| `~/.hermes/scripts/health_check.sh` | 6项健康检查 |
| `/tmp/nanxing_monitor.log` | 监控日志 |
| `/tmp/nanxing_alert_state` | 告警状态（防重复） |

## Cron 配置

```bash
*/5 * * * * /home/agentuser/.hermes/scripts/monitor.sh
```

## Config 变更审计

monitor.sh 每次运行时自动检查 `~/.hermes/config.yaml` 是否有变更，有则 git commit。变更历史通过 `git log` 查看。

GitHub 远程同步：未推送的 commit 自动 push 到 `frankie9a/codex-os-upgrade` 仓库的 `nanxing-config` 分支。

## 部署日期

2026-06-16，作为 6/15 飞书失联 19 小时事故后的 P0 改进。
