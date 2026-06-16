# DeepSeek V4 Pro 401 — Truncated api_key Field Pattern

> **Session**: 2026-05-28 | **Server**: 南星 (VM-0-8-ubuntu) | **Hermes**: v0.14.0
>
> **Key insight**: A *different* 401 root cause from the classic "env var unset" pattern. The `api_key` field itself contains a truncated placeholder, and there is no corresponding env var override.

---

## Error Phenomenon

```
DeepSeek API error: 401 - {"error":{"message":"Authentication Fails","type":"authentication_error"}}
```

- `curl` direct API test with the **real** key → **200 OK** ✅
- `hermes chat --model deepseek-pro:deepseek-v4-pro` → **401** ❌
- `hermes chat --model deepseek:deepseek-v4-pro` → **200 OK** ✅

## Root Cause

**Two providers pointing to the same upstream, but with different auth sources:**

```yaml
providers:
  deepseek-pro:
    base_url: https://api.deepseek.com/v1
    api_key: "sk-ae2...3f49"        # ← Truncated placeholder! Only 12 chars shown
    # No api_key_env fallback

  deepseek:
    base_url: https://api.deepseek.com/v1
    api_key_env: DEEPSEEK_API_KEY   # ← Reads from env var (real 36-char key)
```

| Provider | Auth Source | Key Value | Result |
|:---|:---|:---|:---|
| `deepseek-pro` | Hardcoded `api_key` | `sk-ae2...3f49` (truncated) | **401** |
| `deepseek` | `DEEPSEEK_API_KEY` env var | `sk-da6d5138498b4e04812369f8a5a2fded` (36 chars) | **200** |

**Why the truncated key?**
- Likely created during a config edit where the agent redacted the key for display
- Or copied from a log/output where the system masked the middle portion
- No corresponding env var was set, so there is no fallback auth path

## Diagnostic Ladder

Follow the standard 4-layer ladder from `llm-provider-diagnostics`, but with **key-source awareness**:

### Layer ① — Config Inspection (enhanced)

```bash
# Check ALL auth-related fields for the provider
hermes config show | grep -A 10 'deepseek-pro:'
# OR
grep -A 5 'deepseek-pro:' ~/.hermes/config.yaml
```

**Look for:**
- `api_key` value length (DeepSeek keys are 36 chars: `sk-` + 32 hex)
- Presence of `api_key_env` as fallback
- Whether the value looks truncated (`sk-ae2...3f49` = only 12 chars)

```bash
# Quick key length check
python3 -c "
import yaml
d = yaml.safe_load(open('~/.hermes/config.yaml'))
for name, p in d.get('providers', {}).items():
    key = p.get('api_key', '')
    env = p.get('api_key_env', '')
    if key:
        print(f'{name}: api_key len={len(key)} (expect 36)')
        if len(key) < 20:
            print(f'  ⚠️ TRUNCATED — value: {key}')
    if env:
        print(f'{name}: api_key_env={env}')
"
```

### Layer ② — CLI Smoke Test (cross-provider comparison)

```bash
# Test the failing provider
hermes chat -q "hello" --model deepseek-pro:deepseek-v4-pro -Q 2>&1 | tail -5

# Test the working provider (same model, different auth)
hermes chat -q "hello" --model deepseek:deepseek-v4-pro -Q 2>&1 | tail -5
```

**If same model works with one provider but not another → auth issue, not model/endpoint issue.**

### Layer ③ — Direct API Validation

```bash
# Test with the env var key (what 'deepseek' provider uses)
curl -s https://api.deepseek.com/v1/chat/completions \
  -H "Authorization: Bearer $DEEPSEEK_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-v4-pro","messages":[{"role":"user","content":"hi"}]}' \
  | head -c 200

# Test with the truncated key (what 'deepseek-pro' provider sends)
curl -s https://api.deepseek.com/v1/chat/completions \
  -H "Authorization: Bearer sk-ae2...3f49" \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-v4-pro","messages":[{"role":"user","content":"hi"}]}' \
  | head -c 200
# → Expected: {"error":{"message":"Authentication Fails"}}
```

### Layer ④ — Process Environment Verification

```bash
# Check what the Gateway process actually has in its environment
GATEWAY_PID=$(pgrep -f 'hermes.*gateway' | head -1)
cat /proc/$GATEWAY_PID/environ | tr '\0' '\n' | grep -i deepseek
```

## Fix Strategies

### Strategy A: Switch to the working provider (fastest)

If another provider (`deepseek`) already has correct auth and points to the same upstream:

```yaml
# Change fallback chain to use 'deepseek' instead of 'deepseek-pro'
fallback_model:
  provider: deepseek          # ← Was: deepseek-pro
  model: deepseek-v4-pro
```

**When to use**: Both providers point to `api.deepseek.com`, same key works for both models. No need to fix the broken provider if it's not needed.

### Strategy B: Fix the broken provider's auth

```bash
# Option 1: Replace truncated key with real key (from env var or secure store)
REAL_KEY="$DEEPSEEK_API_KEY"  # Or read from 1Password, vault, etc.
sed -i "s|api_key: \"sk-ae2\.\.\.3f49\"|api_key: \"$REAL_KEY\"|" ~/.hermes/config.yaml

# Option 2: Switch to api_key_env (recommended for security)
sed -i 's|api_key: "sk-ae2\.\.\.3f49"|api_key_env: DEEPSEEK_API_KEY|' ~/.hermes/config.yaml

# Verify
python3 -c "import yaml; d=yaml.safe_load(open('~/.hermes/config.yaml')); print('Key len:', len(d['providers']['deepseek-pro'].get('api_key',''))); print('Env:', d['providers']['deepseek-pro'].get('api_key_env',''))"
```

### Strategy C: Consolidate providers (cleanest)

If both providers point to the same upstream with the same key, keep only one:

```yaml
providers:
  deepseek:
    base_url: https://api.deepseek.com/v1
    api_key_env: DEEPSEEK_API_KEY
    # Removed: deepseek-pro (redundant)

model:
  default: deepseek-v4-pro
  provider: deepseek

fallback_model:
  provider: deepseek
  model: deepseek-v4-pro
```

## Prevention

### Config generation safety checks

When generating or editing `config.yaml`, always:

1. **Validate key length** after writing:
   ```python
   assert len(api_key) == 36, f"DeepSeek key must be 36 chars, got {len(api_key)}"
   assert api_key.startswith('sk-'), "DeepSeek key must start with sk-"
   ```

2. **Never copy keys from redacted output**:
   - Terminal output showing `sk-ae2...3f49` is **not** a valid key
   - Log files with `***` masked keys are **not** valid sources

3. **Prefer `api_key_env` over hardcoded `api_key`**:
   - Env vars are set once in `.env` and reused
   - No risk of truncated keys in config files
   - Easier to rotate without touching config

### Key length reference

| Provider | Key Prefix | Typical Length | Example |
|:---|:---|:---|:---|
| DeepSeek | `sk-` | 36 chars | `sk-da6d5138498b4e04812369f8a5a2fded` |
| OpenAI | `sk-` | 51 chars | `sk-proj-...` |
| Anthropic | `sk-ant-` | ~108 chars | `sk-ant-api03-...` |
| MiniMax | `Bearer ` | 32+ chars | `Bearer eyJ...` |
| Bailian (阿里) | `sk-` | 35 chars | `sk-9faf8a9373874c04ae091f933a1f6770` |

**Rule of thumb**: If the key is shorter than 20 chars or contains `...`, it's truncated.

## Verification After Fix

```bash
#!/bin/bash
set -e

echo "=== DeepSeek Auth Verification ==="

# 1. Config syntax
python3 -c "import yaml; yaml.safe_load(open('~/.hermes/config.yaml')); print('✓ YAML OK')"

# 2. Key length check
python3 -c "
import yaml
d = yaml.safe_load(open('~/.hermes/config.yaml'))
for name, p in d.get('providers', {}).items():
    if 'deepseek' in name.lower():
        key = p.get('api_key', '')
        if key and len(key) < 20:
            print(f'✗ {name}: key truncated ({len(key)} chars): {key}')
            exit(1)
        if key:
            print(f'✓ {name}: key length {len(key)} OK')
        env = p.get('api_key_env', '')
        if env:
            print(f'✓ {name}: uses env var {env}')
"

# 3. CLI smoke test
hermes chat -q "回复'测试成功'" --model deepseek:deepseek-v4-pro -Q | grep -q "测试成功" && echo "✓ CLI test passed"

# 4. Gateway process check
ps aux | grep -E 'hermes.*gateway' | grep -v grep > /dev/null && echo "✓ Gateway running"

echo "=== ALL CHECKS PASSED ==="
```

---

## Related Patterns

| Pattern | Root Cause | Fix |
|:---|:---|:---|
| **Env var unset** (classic) | `api_key_env` points to non-existent env var | Set env var in `.env` or systemd |
| **Truncated key** (this doc) | `api_key` field contains redacted placeholder | Replace with real key or switch to `api_key_env` |
| **Redaction trap** | `env` output shows `***`, copied as literal | Read from source file, not `env` command |
| **Wrong provider name** | `fallback_model.provider` points to non-existent provider | Fix provider name in config |

---

*Cross-reference: `references/deepseek-v4-flash-401-fix.md` (classic env-var-unset pattern)*
*Cross-reference: `references/fallback-provider-configuration.md` (fallback chain configuration)*
