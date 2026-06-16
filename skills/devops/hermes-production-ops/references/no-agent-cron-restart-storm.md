# no_agent cron + Restart=always = 自毁循环

> 南星 · 2026-06-11 事故复盘

## 事故时间线

```
11:30  state.db 损坏（69字节，存的是 ls -la /proc/125631/fd 输出）
11:30  hermes 启动失败 → exit 1 → Restart=always → 无限重启
12:00  南星部署 d8e82f7ab71c 高频自检 cron（每分钟 no_agent）
12:00  cron 每分钟触发 hermes 自愿 exit 1 → 喂给 Restart=always
14:30  老唐察觉南星飞书失联
14:50  微光开始排查
15:44  微光发现 state.db 损坏 → 从 5/26 备份恢复
15:45  飞书通讯恢复
```

## 三因子叠加

只有三个因子同时存在才触发死循环：

| 因子 | 证据 | 修复 |
|------|------|------|
| A. state.db 损坏 | `file state.db` → 非 SQLite | 从 .bak 恢复 |
| B. Restart=always + StartLimitIntervalSec=0 | `systemctl --user show hermes-gateway` | on-failure + 300 + 3 |
| C. no_agent cron 每分钟 | `hermes cron list` → d8e82f7ab71c | 删除 cron |

## 机制链

```
no_agent cron 运行完成 → hermes 自愿 Exiting with code 1
  → Restart=always 立即拉起
  → state.db 损坏导致 SQLite session store not available
  → 启动失败 → exit 1
  → Restart=always 又拉起（StartLimitIntervalSec=0 无熔断）
  → 飞书 WS 反复 ESTAB → 1分钟掉 → 再 ESTAB
```

## 日志特征

```
agent.log:
  gateway.run: SQLite session store not available: file is not a database
  gateway.run: Exiting with code 1 (signal-initiated shutdown without restart request)
  gateway.run: Previous gateway exited cleanly — skipping session suspension
```

## 教训

1. **高频心跳（<5min）不用 cron** — 用 systemd `WatchdogSec=` 或独立独立守护进程
2. **no_agent cron 适合低频任务** — 日级巡检、备份。不适合分钟级自检
3. **部署前必看 Restart= 配置** — `Restart=always` 是已知风险因子
4. **state.db 应纳入每日备份** — 当前只有 5/26 一份备份
