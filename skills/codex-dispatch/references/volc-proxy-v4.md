# volc_proxy 演进史 & v4 最终形态

## 版本演进

| 版本 | 功能 | 问题 |
|------|------|------|
| v1 (20260606) | 透传 Responses API，仅换 Authorization header | v0.137.0 API 格式变，input.status 缺失 → 400 |
| v2 (20260608) | 完整翻译层：Responses→Chat, role 映射, 工具过滤 | stream 协议不兼容，API key 硬编码错误 |
| v3 (20260608) | 精简翻译：/responses→/chat/completions, 强制 stream:false | Chat Completions 响应格式 ≠ Responses 格式，Codex 报 stream disconnected |
| **v4 (20260608)** | **双向翻译**：请求翻译 + 响应反译(Chat→Response format) | ✅ 当前生产版本 |

## v4 代码要点

- **请求翻译**：`input` 数组 → `messages` 数组，`developer` role → `system`，`instructions` → system message
- **响应反译**：Chat Completions JSON → Responses API JSON（`{object:"response", output:[{content:[{type:"output_text",text:"..."}]}]}`）
- **强制 `stream:false`**：stream 协议不兼容，统一用非流式，Codex 可接受单个 JSON 响应
- **路径路由**：`/v1/responses` → `/chat/completions`（火山引擎），其他路径透传

## 启动命令

```bash
# 必须显式传入 ARK_API_KEY，后台进程不继承 shell env
ARK_API_KEY="d7139745-99c2-4f52-9536-b04b30479e33" /usr/bin/python3 /home/agentuser/.codex/volc_proxy.py
```

## 模型可用性

- ✅ `doubao-seed-2-0-lite-260428`：稳定可用
- ⚠️ `deepseek-v4-pro-260425`：火山引擎 chat 端点偶发超时（models API 返回正常）
- 当前 cc-connect 使用 doubao 模型

## 验证命令

```bash
curl -s --max-time 15 "http://127.0.0.1:8791/v1/responses" \
  -X POST -H "Content-Type: application/json" \
  -d '{"model":"doubao-seed-2-0-lite-260428","input":"say OK","stream":false}' \
  | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('object'), d.get('status'))"
# 预期输出: response completed
```

## Codex CLI 版本陷阱

- v0.135.0 ✅ 稳定：Responses API 格式与 volc_proxy v4 兼容
- v0.137.0 ❌ 不可用：新增 developer role、input.status 字段、stream 协议变化
- 降级命令：`npm install -g @openai/codex@0.135.0`
- cc-connect 模型需同步在 `~/.cc-connect/config.toml` 中设置
