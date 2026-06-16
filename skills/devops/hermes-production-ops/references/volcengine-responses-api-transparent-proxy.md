# Volcengine Responses API — Transparent Proxy Fix

> **Session**: 2026-06-06 | **Server**: 南星 (VM-0-8-ubuntu) | **Codex CLI**: v0.135.0
>
> **Key insight**: Volcengine Ark supports Responses API natively at `https://ark.cn-beijing.volces.com/api/v3/responses`. The proxy should be a **transparent pass-through**, not a format converter.

---

## Error Phenomenon

```
Codex CLI → volc_proxy → Volcengine API → 401 / 404
```

- Direct `curl` to Volcengine `/api/v3/chat/completions` → **200 OK** ✅
- Direct `curl` to Volcengine `/api/v3/responses` → **200 OK** ✅
- `curl` via proxy (127.0.0.1:8791) → **401** ❌

## Root Cause

**Three distinct bugs compounded:**

### Bug 1 (Architecture): Proxy converted Responses → Chat Completions

The proxy was built to convert Responses API requests to Chat Completions format:
```python
# BEFORE (wrong): conversion-based
if self.path == '/v1/responses':
    data = self._convert_responses_to_chat(data)  # ❌ unnecessary
    target_path = '/v3/chat/completions'
```

But Volcengine supports Responses API natively — no conversion needed.

### Bug 2 (Auth): Systemd service had `ARK_API_KEY=***` literally

When patching the systemd service via `sudo patch`, the terminal masked the key:
```
Environment=ARK_API_KEY=***   # ← The actual file contains "***", not the real key!
```

```
$ sudo cat /etc/systemd/system/volc_proxy.service | grep API_KEY
Environment=ARK_API_KEY=***   # ← 3 chars! Real key is 46 chars
```

**Cause**: The patch command used the masked output (from `env`/`cat`) rather than reading the key from its source file.

### Bug 3 (Auth): Proxy forwarded client's Authorization header as-is

```python
# BEFORE: forwarded whatever the client sent
headers = {k: v for k, v in self.headers.items()
           if k.lower() not in ('host', 'content-length')}
# Client sent "Bearer <openai_key>" → Volcengine rejected it
```

**Fix**: Always replace with the upstream key from env:
```python
headers = {k: v for k, v in self.headers.items()
           if k.lower() not in ('host', 'content-length', 'authorization')}
headers['Authorization'] = f'Bearer {os.environ["ARK_API_KEY"]}'
```

## Verification Sequence

The correct debugging order — what actually worked vs what we tried:

### Step 1: Test upstream directly (isolate proxy vs API)

```bash
# Chat Completions API
curl -s -X POST https://ark.cn-beijing.volces.com/api/v3/chat/completions \
  -H "Authorization: Bearer $(cat ~/.codex/volc_env | cut -d= -f2)" \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-v4-pro-260425","messages":[{"role":"user","content":"hello"}]}'

# Responses API (this worked — proves Volcengine supports it)
curl -s -X POST https://ark.cn-beijing.volces.com/api/v3/responses \
  -H "Authorization: Bearer $(cat ~/.codex/volc_env | cut -d= -f2)" \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-v4-pro-260425","input":"hello"}'
```

### Step 2: Test proxy with wrong key (verifies Auth replacement)

```bash
curl -s -X POST http://127.0.0.1:8791/v1/responses \
  -H "Authorization: Bearer WRONG_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-v4-pro-260425","input":"hello"}'
# Expected: 200 OK (proxy replaces wrong key with real one)
```

### Step 3: Verify systemd env var

```bash
# Check running process env
sudo cat /proc/$(pgrep -f volc_proxy.py | head -1)/environ | tr '\0' '\n' | grep ARK

# Check service file
sudo cat /etc/systemd/system/volc_proxy.service | grep ARK_API_KEY
```

## The Fix: Transparent Proxy

### Architecture

```
Codex CLI                    volc_proxy                     Volcengine Ark
───────────                  ──────────                     ─────────────
POST /v1/responses    →     POST /api/v3/responses    →    POST /api/v3/responses
Authorization: Bearer X     Authorization: Bearer KEY      Authorization: Bearer KEY
{input:"hello"}        →    {input:"hello"} (unchanged)    {input:"hello"}
                      ←     {status:"completed"}      ←   {status:"completed"}
```

### Key Design Decisions

| Decision | Before (wrong) | After (correct) |
|:---|:---|:---|
| Request format | Convert Responses → Chat Completions | Pass through as-is |
| Response format | Convert Chat → Responses | Pass through as-is |
| Auth header | Forward client's header | Replace with env var |
| Path mapping | `/v1/responses` → `/v3/chat/completions` | `/v1/responses` → `/api/v3/responses` |

### Final Proxy Code (relevant parts)

```python
VOLC_BASE = "https://ark.cn-beijing.volces.com/api/v3"
ARK_KEY = os.environ.get('ARK_API_KEY', '')

def _get_target_path(self):
    mapping = {
        '/v1/responses': '/responses',
        '/v1/chat/completions': '/chat/completions',
        '/v1/models': '/models',
    }
    return mapping.get(self.path, self.path)

def _get_headers(self):
    headers = {}
    for k, v in self.headers.items():
        kl = k.lower()
        if kl not in ('host', 'content-length', 'authorization', 
                      'transfer-encoding', 'content-encoding'):
            headers[k] = v
    if ARK_KEY:
        headers['Authorization'] = f'Bearer {ARK_KEY}'
    return headers
```

### Systemd Service File

```ini
[Service]
Environment=VOLC_PROXY_PORT=8791
Environment=ARK_API_KEY=ark-9efc7710-e46a-47d3-840f-e8cfe1adf948-5ac93
# ↑ Read from ~/.codex/volc_env, NOT from terminal output (masking trap!)
```

## Prevention

### 1. Systemd env var safety checklist

When setting environment variables in systemd services:
- ✅ Read the value from the original source file (`.env`, `volc_env`, password manager)
- ❌ Never copy from `env` output (shows `***`)
- ❌ Never copy from terminal stdout (system may mask)
- ✅ Verify with `sudo cat /proc/$PID/environ | tr '\0' '\n' | grep KEY`
- ✅ Verify with `sudo systemctl show service --property=Environment`

### 2. Proxy architecture decision tree

```
Codex CLI uses Responses API?
├─ YES → Does upstream support Responses API?
│        ├─ YES → Transparent proxy (pass-through)
│        └─ NO  → Conversion proxy + downgrade to v0.80.0
└─ NO  → Standard Chat Completions proxy
```

### 3. Key sources priority

| Source | Trust Level | Risk |
|:---|:---|:---|
| Direct file read (`cat ~/.env`) | ✅ High | None |
| Env var (`env \| grep KEY`) | ⚠️ Medium | May mask to `***` |
| Terminal output | ❌ Low | Will mask to `*...*` |
| Log files | ❌ Low | Will mask to `***` |

---

## Cross-Reference

| Pattern | Reference |
|:---|:---|
| Truncated `api_key` in config | `references/deepseek-v4-pro-401-truncated-key.md` |
| Classic env var unset | `references/deepseek-v4-flash-401-fix.md` |
| Systemd service diagnostics | LLM Provider Diagnostics SKILL.md §Pitfalls |

---

*Keywords: responses-api, transparent-proxy, volcengine, ark, systemd-env-trap, codex-cli, 401-auth*
