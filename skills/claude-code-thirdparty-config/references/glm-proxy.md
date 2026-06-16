# Codex CLI + GLM — Local Protocol Conversion Proxy

## Problem
Codex CLI v0.130+ only supports Responses API. Zhipu GLM only supports Chat Completions.
Solution: a local Python proxy converts Responses → Chat Completions.

## Principle
Codex CLI → POST /v1/responses → Local Proxy (127.0.0.1:8787)
  → Convert to Chat Completions → Zhipu POST /v4/chat/completions
  → Convert response back → Codex CLI

## Critical Pitfalls
1. **SSE reads must be byte-by-byte** (`fp.read(1)`) — chunk reads block on GLM streams
2. **GLM reasoning_content** — `delta.content` may be empty, content is in `delta.reasoning_content`
3. **`@codeproxy/cli` npm package does NOT work with GLM** — strips `/chat/completions` from baseUrl
4. **`/v1/models` endpoint must be implemented** — Codex CLI queries it on startup
5. **base_url no trailing slash**: `http://127.0.0.1:8787/v1` not `.../v1/`

## Config (for codex-thirdparty-provider approach)
```toml
[model_providers.glm]
name = "zai"
base_url = "http://127.0.0.1:8787/v1"
env_key = "OPENAI_API_KEY"
```

## Debugging
- "405 Method Not Allowed" → proxy upstream URL path incorrect (needs /chat/completions)
- "stream disconnected before completion" → SSE read implementation wrong
- "Model metadata not found" → harmless warning
- Connection refused → proxy not running

## Key Implementation
See `codex-cli-glm-proxy/SKILL.md` for full Python proxy code including:
- SSE byte-by-byte reader
- Reasoning content fallback
- Non-streaming response converter
