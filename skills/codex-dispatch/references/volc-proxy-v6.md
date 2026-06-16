# volc_proxy v6 — 真正流式的 Responses ↔ Chat Completions 代理

## 版本演进

| 版本 | 上游 | 流式方式 | 首事件延迟 | 结果 |
|------|------|---------|-----------|------|
| v4 | 火山引擎 ARK | 透传 buffered | <3s | ✅ 正常3天 |
| v5 | DeepSeek 直连 | 全量缓冲 + Content-Length | 15s | ❌ stream disconnected |
| **v6** | **DeepSeek 直连** | **逐事件 flush + chunked** | **0.94s** | ✅ |

## v5 的致命缺陷

v5 的流式路径：
```python
resp_bytes = resp.read()       # 阻塞读取全部 DeepSeek 响应（15s）
# ... 生成所有 SSE 事件 ...
payload = '\n'.join(events).encode()
self.send_header('Content-Length', str(len(payload)))  # 一次性 Content-Length
self.wfile.write(payload)      # 一次性写
```

问题：`resp.read()` 阻塞直到 DeepSeek 完成整个流式响应，Codex CLI 在此期间**收不到任何数据**，超时（~15s）后触发 `stream disconnected before completion: stream closed before response.completed`。

## v6 的修复

```python
# 先发送 HTTP 响应头（无 Content-Length → chunked transfer）
self.send_response(200)
self.send_header('Content-Type', 'text/event-stream')
self.send_header('Cache-Control', 'no-cache')
self.end_headers()

# 立即发送 response.created
self._sse_write('response.created', {...})

# 边读 DeepSeek SSE 边翻译边发送
for raw_line in resp:          # 逐行读取 DeepSeek 流式响应
    chunk = parse_sse(raw_line)
    content = extract_content(chunk)
    if content:
        self._sse_write('response.output_text.delta', {'delta': content})
        self.wfile.flush()     # ← 立即 flush，客户端立刻收到

# 最后发送 response.completed
self._sse_write('response.completed', {...})
```

关键改动：
1. **无 Content-Length** → HTTP chunked transfer encoding 自动启用
2. **逐个事件 flush** → 每个 `output_text.delta` 后立即 `wfile.flush()`
3. **首事件 0.94s** → `response.created` 在收到第一个 DeepSeek chunk 前就发送

## 部署

```bash
# systemd 管理（推荐）
sudo systemctl status volc_proxy.service

# 服务文件：/etc/systemd/system/volc_proxy.service
# 环境变量 ARK_API_KEY 设置为 DeepSeek key (sk-ae2...)
# Restart=always, RestartSec=5
```

## 诊断

```bash
# 检查服务状态
systemctl status volc_proxy.service --no-pager

# 测试模型列表
curl -s http://127.0.0.1:8791/models

# 测试流式响应（应 < 2s 收到首事件）
time curl -s -N -X POST http://127.0.0.1:8791/v1/responses \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-chat","input":"say hi","stream":true,"max_output_tokens":10}'
```

## 备份

- 当前版本：`/home/agentuser/.codex/volc_proxy.py`
- 备份：`/home/agentuser/.codex/volc_proxy.py.bak.*`
- v4 原始版：`/home/agentuser/.codex/volc_proxy.py.bak.20260608-093246`
