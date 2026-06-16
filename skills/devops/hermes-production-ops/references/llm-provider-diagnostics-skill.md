# LLM Provider Diagnostics — Original SKILL.md Reference

> Full content of the former `llm-provider-diagnostics` skill, preserved for reference.
> Active content is in `hermes-production-ops` §三十.

## Original Description

Diagnose and resolve LLM provider failures (401, 400, timeout, no response) on remote Hermes deployments. Uses a layered, CLI-first, fail-fast ladder.

## 4-Layer Diagnostic Ladder

| Layer | Tool/Command | Purpose | Why First? |
|-------|--------------|---------|------------|
| ① Config Inspection | `hermes config show | grep -A 10 'provider_name:'` | Confirm config correctness | Fastest |
| ② CLI Smoke Test | `hermes chat -q 'hello' --provider X --timeout 30` | Bypass gateway & restarter | Separates Hermes from infra |
| ③ Direct API Validation | `curl` to both `/chat/completions` and `/responses` | Bypass all Hermes layers | Isolates network/auth |
| ④ Restarter/Gateway Integration | `curl POST http://127.0.0.1:18999/restart` | Validate restarter policy | Last resort |

## Key Pitfalls (from original)

- **Never assume a provider doesn't support Responses API** without verifying. Search official docs or test the endpoint directly.
- **Never copy API keys from masked terminal output.** When `env` shows `***`, the value IS `***` literally. Read from source file.
- **HTTP/1.0 + Transfer-Encoding: chunked is incompatible.** Use `Content-Length` header instead.
- **HTTP/1.1 SSE without Connection: close → hang.** Always add `Connection: close` before `end_headers()`.
- **Don't treat `codex exec` failure as proof of proxy failure.** Verify with actual cc-connect/Feishu end-to-end test.

## Responses API Proxy Architecture

When upstream supports Responses API natively, use transparent proxy (replace Authorization header only, forward request body as-is). When upstream doesn't (e.g., DeepSeek), must translate between Responses API ↔ Chat Completions with SSE streaming.

## Verification Checklist

- ✅ `hermes chat` returns text (not hang/error)
- ✅ `curl` to upstream API returns `200` + content
- ✅ No `401`/`400` in gateway.log
- ✅ Port is listening (`ss -tlnp | grep :<port>`)

## Original References (moved to hermes-production-ops/references/)

- `references/deepseek-v4-flash-401-fix.md`
- `references/deepseek-v4-pro-401-truncated-key.md`
- `references/kimi-cn-api-key-misroute.md`
- `references/glm-5.1-codex-responses-only.md`
- `references/moon-bridge-model-mismatch-diag.md`
- `references/deepseek-pro-fallback-silent-skip.md`
- `references/volcengine-responses-api-transparent-proxy.md`
