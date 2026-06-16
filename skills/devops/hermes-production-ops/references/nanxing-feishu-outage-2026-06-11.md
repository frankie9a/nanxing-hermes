# 南星飞书失联事故复盘 · 2026-06-11

## 三因子叠加

| 因子 | 说明 |
|------|------|
| A. systemd `Restart=always` + `StartLimitIntervalSec=0` | 5/11 上线配置债，任何 exit 都无限重启 |
| B. `d8e82f7ab71c` no_agent cron 每分钟触发 exit 1 | 南星部署的高频自检 → hermes 自愿退出 → Restart=always 立即拉起 |
| C. state.db 损坏（69 字节非 SQLite） | 某次异常退出写入坏数据 → Gateway 启动失败 |

## 机制链

```
state.db 损坏 → Gateway 启动失败 exit 1
Restart=always 无限拉起 → 每次 5s 后退出
高频 cron 每分钟 → 又提供新 exit 1 信号
飞书 WS 反复 ESTAB→1分钟掉→再 ESTAB→再掉
```

## 教训

1. **高频心跳（<5min）绝对不能用 no_agent cron** — cron 退出触发 exit 1 = 给 `Restart=always` 提供信号源。应用层心跳应该用 systemd `WatchdogSec=` 或独立 watchdog 守护进程。
2. **部署新服务必须走"影响面-回滚-观察"三件套**
3. **systemd 熔断四件套是生产基线**（见 hermes-production-ops 第二十二节）
4. **state.db 应加每日完整性自检**（`<1MB` 则告警）

## 修复

| 修复 | 命令 |
|------|------|
| 恢复 state.db | `cp state.db.bak.1779796101 state.db` |
| systemd 熔断 | `Restart=always`→`on-failure`, `StartLimitIntervalSec=300`, `StartLimitBurst=3` |
| 删高频 cron | `hermes cron remove d8e82f7ab71c` |
| state.db 自检 | cron `0 3 * * *` → `state-db-audit.sh` |
