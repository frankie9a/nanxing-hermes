# volc_proxy.py status 补丁陷阱与正确修复（2026-06-01）

## 问题

`volc_proxy.py` 的 `input.status` 补丁经过两轮修复：

### 第一轮（2026-05-31）：无条件补 status

```python
# ❌ 错误：对所有请求都加 status
if isinstance(data.get('input'), list):
    for item in data['input']:
        if isinstance(item, dict) and 'status' not in item:
            item['status'] = 'completed'
```

**问题**：对简单用户消息（如 `{"role":"user","content":"hi"}`）也加 `status: completed`，火山引擎返回 400：

```
InvalidParameter: Mismatch type []*responses.ContentItem with value
```

### 第二轮（2026-06-01）：仅续接时补 status

```python
# ✅ 正确：只在有 previous_response_id 时补 status
if 'previous_response_id' in data and isinstance(data.get('input'), list):
    patched = 0
    for item in data['input']:
        if isinstance(item, dict) and 'status' not in item:
            item['status'] = 'completed'
            patched += 1
    if patched > 0:
        print(f"[proxy] Added status to {patched}/{len(data['input'])} items (continuation)")
```

## 根因

火山引擎 Responses API 的 `status` 字段只在**多轮对话续接场景**（带 `previous_response_id`）时需要。简单文本请求不应携带此字段。

## 验证

```bash
# 简单请求验证（不应含 status）
curl -s -X POST http://127.0.0.1:8791/responses \
  -H "Authorization: Bearer $ARK_API_KEY" \
  -d '{"model":"deepseek-v4-pro-260425","input":[{"role":"user","content":"hi"}],"max_output_tokens":20}'
# 期望：200 OK，正常返回
```
