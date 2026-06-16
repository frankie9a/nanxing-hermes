# 日常状态检查工作流

> **触发条件**：用户（老唐）询问"在吗？kimi是否有异常？今天的主要工作进展反馈一下"或类似日常状态确认。

## 检查清单

### 1. 服务存活检查

```bash
ps aux | grep -E "hermes|gateway" | grep -v grep
```

**注意**：南星当前 gateway 进程为手动启动（`nohup hermes gateway`），`systemctl is-active hermes` 会返回 `inactive`。以进程存在为准，不以 systemd 状态为准。

### 2. 主模型链路检查

```bash
# Kimi 429 监控日志
tail -50 ~/.hermes/logs/kimi_429_report.log

# 最近入站消息（确认飞书通道正常）
tail -100 ~/.hermes/logs/gateway.log | grep "inbound message" | tail -20

# 关键告警
tail -50 ~/.hermes/logs/errors.log
```

### 3. 今日工作产出检查

```bash
# 今日更新的 skills
find /home/agentuser/.hermes/skills -type f -name "*.md" -newermt "today" | sort

# 今日新增的脚本
find /home/agentuser/.hermes/scripts -type f -newermt "today" | sort
```

### 4. 磁盘 / 资源检查（快速）

```bash
free -h | grep Mem
df -h /home/agentuser | tail -1
```

## 报告结构

向老唐汇报时按以下四段式组织：

| 段落 | 内容 | 示例 |
|:---|:---|:---|
| **模型状态** | Kimi 是否正常，是否有 429 / stream drop / 认证错误 | "当前正常。凌晨 01:18 出现一次 429，已恢复。" |
| **今日进展** | 新建/更新的 skills、scripts、配置变更 | "新建 3 个 Skill，2 个脚本…" |
| **待处理事项** | 需关注但暂无需行动的告警 | "Memory 已满 2,126/2,200，需要清理" |
| **需要决策** | 需用户拍板的事项 | "PPT 质量标准已确认，是否继续投入？" |

## 注意事项

- **429 监控已自动化**：`scripts/kimi_429_monitor.sh` 周期性运行，检查该日志即可，无需手动翻查原始 gateway.log。
- **辅助客户端 401 错误**：`errors.log` 中 `openrouter` / `nous` 的 `payment / credit error` 或 `Invalid Authentication` 与 Kimi 主链路无关，属于未配置 auxiliary provider 的预期行为，**无需特别报告**。
- **Memory 限制**：Hermes memory 上限 2,200 chars。当 `memory` 工具返回 `would exceed the limit` 时，需主动清理旧条目，否则后续会话无法写入新记忆。
