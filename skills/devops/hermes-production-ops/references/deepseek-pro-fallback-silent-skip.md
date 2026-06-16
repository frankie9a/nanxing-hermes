# deepseek-pro Fallback Silent Skip Root Cause

**Date**: 2026-06-07
**Symptom**: kimi-for-coding hit 429 rate limits, fallback chain did not activate despite `deepseek-v4-pro (deepseek-pro)` being configured as first fallback.

## Investigation Path

### Step 1: Verify fallback code logic
Read `run_agent.py` around line 1755-1780. The fallback iteration loop:

```python
for fbe in self._config.get('fallback_providers', []):
    provider = fbe.get('provider') or fb_entry.provider
    model = fbe.get('model') or fb_entry.model
    _fb_client = resolve_provider_client(provider, model)
    if _fb_client is not None:          # ← Skip None without error
        # activate fallback
        break
if not _fb_resolved:
    # Raise error only if ALL fallbacks failed
```

Key insight: `if _fb_client is not None` means any provider resolving to `None` is **silently skipped** — no warning, no log.

### Step 2: Check what `resolve_provider_client` does
Traced to `auth.py`. The function checks `PROVIDER_REGISTRY`:

```python
PROVIDER_REGISTRY = {
    "deepseek": ProviderConfig(id="deepseek", ...),
    "openai": ProviderConfig(id="openai", ...),
    ...
    # ← "deepseek-pro" NOT HERE
}
```

When called with `provider="deepseek-pro"`, `resolve_provider_client` can't find it in PROVIDER_REGISTRY and returns `None`.

### Step 3: Verify config YAML validity
`config.yaml` has both in `providers:` section:

```yaml
providers:
  deepseek:
    api_key: ${DEEPSEEK_API_KEY}
    base_url: https://api.deepseek.com/v1
    default_model: deepseek-v4-flash
  deepseek-pro:                  # ← Exists in YAML but NOT in PROVIDER_REGISTRY
    api_key: ${DEEPSEEK_API_KEY}
    base_url: https://api.deepseek.com/v1
    default_model: deepseek-v4-pro
```

Both point to same endpoint and use same env var. The YAML config is valid — but irrelevant for fallback resolution because the main model chain uses PROVIDER_REGISTRY, not the YAML providers section.

### Step 4: Confirm by raw Python test

```bash
cd ~/.hermes/hermes-agent-v0.14.0/venv/lib/python3.12/site-packages/
python3 -c "
from hermes_cli.auth import PROVIDER_REGISTRY
print('deepseek-pro registered:', 'deepseek-pro' in PROVIDER_REGISTRY)
print('deepseek registered:', 'deepseek' in PROVIDER_REGISTRY)
"
```

Output:
```
deepseek-pro registered: False
deepseek registered: True
```

## Fix

One-line change in `config.yaml`:

```diff
 fallback_providers:
 - model: deepseek-v4-pro
-  provider: deepseek-pro
+  provider: deepseek
 - model: deepseek-v4-flash
   provider: deepseek
```

Since both entries use the same `base_url` and `api_key`, the only change needed is the provider name.

## Why It Worked Before (2026-05-28)

Log from 2026-05-28 shows `deepseek-pro` activated as fallback. This likely worked under a different Hermes build or config version where the provider resolution path was different. A subsequent upgrade (the v0.14.0 venv install) changed the resolution logic to strictly check PROVIDER_REGISTRY.

## Performance Impact

- **Before fix**: `deepseek-v4-pro` (the paid tier) was **never** used as fallback — the chain silently skipped to `deepseek-v4-flash`
- **After fix**: Both fallback tiers now work correctly
