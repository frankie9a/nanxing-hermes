# hermes -z oneshot 模式 · 脚本调用最佳实践

## 命令

```bash
hermes -z "问题文本" -m <model> --provider <provider> --yolo 2>/dev/null
```

- `-z` / `--oneshot`：单次问答，**仅输出纯文本回复**。无 banner、无 spinner、无 session_id
- `--yolo`：跳过交互式确认
- `2>/dev/null`：抑制日志输出到 stderr

## 用途

- SSH 远程调用（微光→南星 reply bridge）
- cron 脚本批量调用
- 任何需要从 hermes 获取纯文本回复的自动化场景

## 示例：南星 reply bridge

```bash
#!/bin/bash
# /home/agentuser/.hermes/scripts/nanxing-reply.sh
VENV=/home/agentuser/.hermes/hermes-agent-v0.14.0/venv/bin/hermes
$VENV -z "$1" -m deepseek-v4-pro --provider deepseek --yolo 2>/dev/null
```

微光调用：`ssh agentuser@1.12.253.209 "/home/agentuser/.hermes/scripts/nanxing-reply.sh 问题"`

## 对比

| 方式 | 输出 | 稳定性 |
|------|------|--------|
| `hermes chat -q` | TUI 框线 + 交互 | ❌ regex 抓不稳 |
| `hermes -z` | 纯文本 | ✅ 零解析 |
