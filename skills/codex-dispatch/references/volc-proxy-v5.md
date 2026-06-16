# volc_proxy v5 — DeepSeek 直连 + SSE 流式修复

**日期**: 2026-06-08
**触发**: 火山引擎 ARK key (d71397... 和 ark-9e...) 全部失效，Kimi key 也失效
**迁移**: volc_proxy 上游从 `https://ark.cn-beijing.volces.com/api/v3` → `https://api.deepseek.com/v1`
**模型**: `deepseek-chat`（DeepSeek 官方）
**Key**: `DEEPSEEK_API_KEY` 来自 `~/.hermes/.env` (sk-ae2...)

## 关键发现

### 1. API Key 验证阶梯
```
① 直接 curl 上游 API       → 最快排除 key/网络问题
② 通过 proxy 非流式请求     → 验证 proxy 翻译逻辑
③ 通过 proxy 流式请求       → 验证 SSE 协议
④ 端到端 (cc-connect→Codex) → 最终验证
```
**Pitfall**：execute_code 和 terminal 的 curl 可能走不同网络上下文（key 在 execute_code 里有效，terminal 里无效）。

### 2. HTTP/1.0 + Chunked Encoding 不兼容
```
❌ HTTP/1.0 + Transfer-Encoding: chunked → 14 字节截断
✅ HTTP/1.0 + Content-Length + 缓冲写入 → 完整流式响应
```
**根因**: Python `http.server.BaseHTTPRequestHandler` 使用 HTTP/1.0，`self.wfile.write()` 不自动分块。手动设置 `Transfer-Encoding: chunked` 但不手动分块数据，导致浏览器/curl 解析失败。
**修复**: 缓冲所有 SSE 事件 → 计算总长度 → 设置 Content-Length → 一次性写入。

### 3. Systemd + 手动进程冲突
systemd `volc_proxy.service` 使用旧 key（`ark-9e...`），每次启动 → 端口冲突 → 崩溃 → 5秒后重启 → 循环。
**修复**: `systemctl mask volc_proxy`（不是 stop，stop 可以被其他依赖触发重启）。

## Proxy v5 架构

```
Codex CLI (Responses API, stream:true)
    ↓ POST /responses → 127.0.0.1:8791
volc_proxy v5
    ├─ _translate_request(): Responses→Chat Completions, 保留 stream 偏好
    ├─ do_POST(): 
    │   ├─ stream=true → 缓冲完整 DeepSeek SSE → 翻译为 Responses SSE → Content-Length + 一次性写入
    │   └─ stream=false → Chat→Response JSON → 一次性写入
    └─ do_GET(): 透传 /models 等 GET 请求
    ↓ POST /v1/chat/completions
DeepSeek API (api.deepseek.com)
```

## 启动命令
```bash
# 1. 确保 systemd 不会干扰
sudo systemctl mask volc_proxy
sudo systemctl stop volc_proxy

# 2. 清端口
fuser -k 8791/tcp 2>/dev/null

# 3. 启动（显式传 key）
ARK_API_KEY=$(grep DEEPSEEK_API_KEY ~/.hermes/.env | cut -d= -f2) \
  nohup python3 ~/.codex/volc_proxy.py > /dev/null 2>&1 &
```

## 健康检查
```bash
# 非流式
curl -s http://127.0.0.1:8791/responses -X POST \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-chat","input":[{"role":"user","content":"OK"}],"stream":false}' \
  | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('status'))"
# 预期: completed

# 流式
curl -s --max-time 15 http://127.0.0.1:8791/responses -X POST \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-chat","input":[{"role":"user","content":"OK"}],"stream":true}' \
  | grep -c "response.completed"
# 预期: 1
```

## 替代 Provider
当 DeepSeek 也不可用时：
- **智谱 GLM-4-Plus**: key `ZHIPU_API_KEY` 来自 `~/.hermes/.env` (dba59c...)
- 端点: `https://open.bigmodel.cn/api/paas/v4/chat/completions`
- 需改 volc_proxy 上游 URL 和模型名映射

## Codex 配置同步
```toml
# ~/.codex/config.toml 关键项
model_provider = "deepseek"
model = "deepseek-chat"
[model_providers.deepseek]
base_url = "http://127.0.0.1:8791"
env_key = "DEEPSEEK_API_KEY"
wire_api = "responses"
```
