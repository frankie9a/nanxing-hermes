# volc_proxy v7 流式 SSE 翻译参考

## 架构

```
Codex CLI (Responses API) → volc_proxy:8791 → DeepSeek API (Chat Completions)
         SSE events ← volc_proxy translates ← SSE chunks
```

## v4→v7 演进（关键教训）

| 版本 | 模式 | send_response | 首事件 | 结果 |
|------|------|--------------|--------|------|
| v4 | 火山透传+buffered | urlopen后 | <3s | ✅（火山原生 Responses API） |
| v5 | DeepSeek+buffered | urlopen后 | 15s | ❌ Codex CLI 超时 |
| v6 | DeepSeek+逐事件flush | urlopen后 | 0.94s(curl)→15s(CLI) | ❌ BrokenPipeError |
| v7 | DeepSeek+逐事件flush | urlopen前 | 即时200 | ✅ curl/httplib验证通过 |

**v6→v7 根因**：`send_response()` 在 `urlopen()` 之后 → DeepSeek 响应慢时 Codex CLI 已超时断开 → `BrokenPipeError`。v7 将响应头提前，Codex CLI 立刻收到 200 OK 不再超时。

## 关键陷阱

### 1. Python pyc 缓存
**症状**：修改 `.py` 文件后行为未变。
**根因**：`__pycache__/volc_proxy.cpython-312.pyc` 缓存了旧字节码。
**修复**：`rm -rf /home/agentuser/.codex/__pycache__/`，每次部署后执行。

### 2. usage 字段键名翻译
DeepSeek → OpenAI Responses:
- `prompt_tokens` → `input_tokens`
- `completion_tokens` → `output_tokens`
- `total_tokens` → `total_tokens`（不变）

不翻译会导致 Codex CLI 解析 usage 失败。

### 3. HTTP 协议版本
Codex CLI 期望 `HTTP/1.1`。Python http.server 默认为 `HTTP/1.0`。
修复：`protocol_version = 'HTTP/1.1'` + `Connection: close` header。

### 4. Codex CLI `exec` vs cc-connect 链路
`codex exec` 直接调用可能因 SSE 兼容性报 `stream disconnected`（即使 volc_proxy 响应完全正确）。但 cc-connect 飞书链路使用不同代码路径。**优先通过飞书 CC-Bot 端到端验证**。

### 5. systemd 双实例冲突
同时存在系统级 `volc_proxy.service` 和用户级 `volc-proxy.service` 时，端口 8791 争抢导致重启风暴。统一到系统级 service，mask 用户级。

## 部署检查清单

```bash
# 1. 清除缓存
rm -rf /home/agentuser/.codex/__pycache__/

# 2. 确认 systemd 配置正确
sudo systemctl cat volc_proxy.service | grep ARK_API_KEY
# 应该有: Environment=ARK_API_KEY=sk-ae2...

# 3. 重启
sudo systemctl restart volc_proxy.service

# 4. 验证
curl -s http://127.0.0.1:8791/models | python3 -c "import sys,json; print(json.load(sys.stdin)['data'])"

# 5. 确认无错误
sudo journalctl -u volc_proxy.service --no-pager -n 5
```

## 当前密钥状态 (2026-06-08)

| Key | 值 | 状态 |
|-----|-----|------|
| DEEPSEEK_API_KEY | `sk-ae2...3f49` | ✅ 可用 |
| ARK_API_KEY (旧) | `ark-9efc...5ac93` | ❌ 已失效 |
| ARK_API_KEY (旧) | `d71397...9e33` | ❌ 已失效 |
| KIMI_API_KEY | `sk-kimi-bxBk...` | ❌ 已失效 |

volc_proxy 使用 `ARK_API_KEY` 环境变量，实际值为 DeepSeek key `sk-ae2...`。
