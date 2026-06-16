# v0.10.0 Fallback Provider Behavior — Root Cause & Fix

## 🔍 What Actually Happens

Hermes v0.10.0's `fallback_providers:` list is **not a retry chain**. It is a **single-entry switch**:

1. Gateway loads all providers from `config.yaml`.
2. On first API failure (e.g., HTTP 401), it looks at `fallback_providers[0]`.
3. If that provider is *loaded and valid*, it uses it.
4. If that provider is *not loaded* (e.g., due to `thinking:` field error, missing `api_key`, or YAML parse failure), gateway **does NOT try `fallback_providers[1]`. It aborts with the original error.**

This is a known limitation in v0.10.0 — not a misconfiguration.

## 📜 Evidence from Logs

```
WARNING hermes_cli.config: providers.deepseek-pro: unknown config keys ignored: reasoning_effort, thinking
...
⚠️ Non-retryable error (HTTP 401) — trying fallback...
❌ Non-retryable error (HTTP 401): HTTP 401: Incorrect API key provided...
```

→ The `unknown config keys ignored` warning proves `deepseek-pro` was *not loaded*. So even though `deepseek-chat` was second in the list, gateway never tried it.

## ✅ How to Fix

1. **Remove all unknown fields** from *every* provider in `config.yaml`: `thinking:`, `reasoning_effort:`, `temperature:`, etc.
2. **Ensure the first `fallback_providers` entry has no syntax errors**: valid `api_key`, correct `base_url`, and exact `model` name.
3. **Verify it loads**: After restart, run `grep -i 'Loading provider deepseek-chat' /var/log/hermes.log`. If absent, the provider failed to load.

> ⚠️ Never use `sed -i '1s/^/default_provider: x/'` — it breaks YAML. Use `yq` or append safely.

## 📚 Related

- `hermes-gateway-diagnosis` → full diagnosis protocol
- `deepseek-v4-thinking-mode-diagnostics` → how to remove `thinking:` safely