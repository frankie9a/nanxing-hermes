# Provider Endpoint Quirks

Quick-reference for provider-specific endpoint / key-region mismatches that cause 401 or credential-pool exhaustion in Hermes.

## Kimi / Moonshot

| Key Type | Valid Endpoint | Hermes Provider Name | Env Var |
|----------|---------------|----------------------|---------|
| China mainland key | `https://api.moonshot.cn/v1` | `kimi-coding-cn` | `KIMI_CN_API_KEY` |
| International key | `https://api.moonshot.ai/v1` | `kimi-coding` | `KIMI_API_KEY` |

### Symptom
- `RuntimeError: Provider 'kimi-coding' is set in config.yaml but no API key was found`
- `credential pool: no available entries (all exhausted or empty)`
- curl direct test succeeds, but Hermes still fails → endpoint mismatch

### Fix
1. Confirm key region: `curl https://api.moonshot.cn/v1/models -H "Authorization: Bearer $KEY"`
2. If OK → use provider `kimi-coding-cn`, ensure `.env` has `KIMI_CN_API_KEY`
3. If that fails but `api.moonshot.ai` works → use provider `kimi-coding`, ensure `.env` has `KIMI_API_KEY`
4. Restart Hermes after `.env` / `config.yaml` change

### Historical Fix (Nanxing, 2026-05-26)
Key `sk-ZYHLuYCVhzmio5k8gf3waqsfY64f5lgkvIMA4BipZkfT7EB1` was a China-region key.
Hermes default `kimi-coding` pointed to `api.moonshot.ai` → persistent 401 → credential pool marked exhausted.
Resolution: switched `provider:` to `kimi-coding-cn`, added `KIMI_CN_API_KEY=$KIMI_API_KEY` in `.env`.

## DeepSeek

- China region: `https://api.deepseek.com/v1` (provider `deepseek`)
- No separate `-cn` suffix in current Hermes versions; use `deepseek-chat` for non-reasoning mode to avoid reasoning_content 400 errors.

## MiniMax

| Model | Type | Output Style | Notes |
|-------|------|-------------|-------|
| MiniMax-M2.7 | 常规模型 | 直接回复 | 简洁直接，但运维场景偶有遗漏 |
| **MiniMax-M3** | **推理模型** | `<think>...</think>` + 回复 | 先推理再回答，系统性更强。`max_tokens` 需足够容纳思考过程 |

### M3 验证要点

- 认证方式：`Authorization: Bearer <key>`（非 `x-api-key`）
- API 端点：`https://api.minimaxi.com/v1/chat/completions`
- Key 可能不在 `config.yaml` 中直接指定，而是通过 `.env` 的 `MINIMAX_CN_API_KEY` 注入
- Hermes 通过 `base_url: https://api.minimaxi.com/anthropic` 使用 Anthropic 兼容接口

### 切换 M2.7 → M3

```bash
# 仅需改两个字段，无需重启 Gateway（下次会话生效）
python3 << 'PYEOF'
import yaml
config = yaml.safe_load(open("/root/.hermes/config.yaml"))
config["model"]["default"] = "MiniMax-M3"
config["providers"]["minimax-cn"]["default_model"] = "MiniMax-M3"
with open("/root/.hermes/config.yaml", "w") as f:
    yaml.dump(config, f, default_flow_style=False, allow_unicode=True, sort_keys=False)
PYEOF
```

## General Rule
When a provider has both China and international endpoints, the API key is **tied to the region it was issued in**. Using the wrong endpoint produces 401, which Hermes may persist as "exhausted" in the credential pool. Always verify with a direct curl to both endpoints before declaring a key dead.
