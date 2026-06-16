# volc_proxy v3：精简翻译 + Codex CLI 版本兼容矩阵

## 最新状态 (2026-06-08)

- **Codex CLI**: v0.135.0（从 v0.137.0 回退）
- **volc_proxy**: v3 精简版（110 行单文件）
- **模型**: `doubao-seed-2-0-lite-260428`（火山引擎直接可用）
- **路径**: `/home/agentuser/.codex/volc_proxy.py`
- **端口**: `127.0.0.1:8791`

## v3 核心逻辑

```python
# /responses → /chat/completions
if '/responses' in path:
    path = '/chat/completions'
    # 最小翻译: input → messages
    msgs = []
    for item in data['input']:
        role = 'system' if item['role'] == 'developer' else item['role']
        msgs.append({'role': role, 'content': item['content']})
    data = {'model': model, 'messages': msgs, 'stream': False}
```

## Codex CLI 版本兼容矩阵

| Codex 版本 | volc_proxy | 关键差异 | 状态 |
|-----------|-----------|---------|------|
| v0.135.0 | v1 (透传) | Responses API 直接兼容 | ✅ 当前使用 |
| v0.137.0 | v2 (完整翻译) | 新增 `input.status`、`developer` role、流式格式 | ❌ 多坑待填 |

## v0.137.0 升级踩坑记录

| 坑 | 错误消息 | 根因 | 修复 |
|----|---------|------|------|
| 1 | `MissingParameter: input.status` | v0.137 发送 `input.status` 参数，火山不认 | 翻译层剥离该字段 |
| 2 | `InvalidParameter: developer role` | 火山仅支持 system/user/assistant/tool | `developer→system` 映射 |
| 3 | `stream disconnected before completion` | 流式 SSE 格式不匹配 | `stream: false` 强制关流 |
| 4 | `401 Unauthorized` | 代理进程环境变量未继承 | 启动时显式 `ARK_API_KEY=...` |

## 重启命令

```bash
fuser -k 8791/tcp 2>/dev/null; sleep 1
ARK_API_KEY="d7139745-99c2-4f52-9536-b04b30479e33" \
  /usr/bin/python3 /home/agentuser/.codex/volc_proxy.py &
```

## 验证

```bash
curl -s --max-time 20 http://127.0.0.1:8791/v1/responses \
  -X POST -H "Content-Type: application/json" \
  -d '{"model":"doubao-seed-2-0-lite-260428","input":"say OK","stream":false}'
# 预期: {"choices":[{"message":{"content":"OK"}}]}
```

## 模型可用性 (2026-06-08)

| 模型 | 端点 | 状态 |
|------|------|------|
| `doubao-seed-2-0-lite-260428` | chat/completions | ✅ 可用 |
| `deepseek-v4-pro-260425` | chat/completions | ❌ 挂起/无响应 |
| `deepseek-v4-flash-260425` | chat/completions | 未测试 |

## v0.137 适配专项计划

待后续处理的完整适配方案：
1. 流式响应翻译（SSE 格式对齐）
2. tool call 格式映射（Responses API tool → Chat Completions function_call）
3. 模型名统一（去除火山平台差异）
4. `output_text` 响应字段映射
5. 环境变量持久化（systemd unit 注入 ARK_API_KEY）
