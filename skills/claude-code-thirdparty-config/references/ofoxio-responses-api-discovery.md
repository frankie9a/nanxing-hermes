# ofox.io Responses API 模型差异发现（2026-06-01）

## 关键发现

ofox.io 对 `/v1/responses` 端点的支持**按模型族区分**：

| 模型 | `/v1/responses` | 状态 |
|------|----------------|------|
| `openai/gpt-5.4-mini` | ✅ 200 OK | Codex CLI 直连可用 |
| `openai/gpt-5.4` | ✅ 200 OK | Codex CLI 直连可用 |
| `deepseek/deepseek-v4-pro` | ❌ 404 | 不可直连 |
| `deepseek/deepseek-v4-flash` | ❌ 404 | 不可直连 |

## 影响

- **ofox.io GPT 模型**：可直连 Codex CLI，无需代理，配置最简单
- **ofox.io DeepSeek 模型**：无法通过 responses API 调用，不能直连 Codex CLI
- **火山引擎 DeepSeek**：需过滤代理（`volc_proxy.py`），但 Responses API 可用

## 验证命令

```bash
OFOX_KEY="sk-of-..."

# GPT-5.4-mini → responses ✅
curl -s -X POST https://api.ofox.io/v1/responses \
  -H "Authorization: Bearer $OFOX_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"openai/gpt-5.4-mini","input":[{"role":"user","content":"hi"}],"max_output_tokens":20}'

# DeepSeek V4 Pro → responses ❌ 404
curl -s -X POST https://api.ofox.io/v1/responses \
  -H "Authorization: Bearer $OFOX_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek/deepseek-v4-pro","input":[{"role":"user","content":"hi"}],"max_output_tokens":20}'
```

## 与火山引擎的对比

| 维度 | 火山引擎 DeepSeek | ofox.io GPT | ofox.io DeepSeek |
|------|-------------------|------------|-----------------|
| Responses API | ✅ `/v3/responses` | ✅ `/v1/responses` | ❌ 404 |
| 代理需求 | 需要（过滤字段） | 不需要 | — |
| 配置复杂度 | 中（代理守护） | 低（直连） | — |
| 成本 | 低 | 中高 | — |
