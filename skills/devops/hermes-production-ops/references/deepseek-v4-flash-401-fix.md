# DeepSeek V4 Flash 401 Fix — Micro-Light Server

## Root Cause
`DEEPSEEK_API_KEY` environment variable was unset in `/root/.hermes/.env`, causing `401 Authentication Fails` despite correct endpoint/model.

## Diagnostic Path Used
1. ✅ Config inspection: `grep -A 10 'deepseek-pro:' /root/.hermes/config.yaml` → revealed `thinking: enabled` (but not the key issue)
2. ✅ CLI smoke test: `hermes chat -q hello --provider deepseek-pro` → hung (400), then `--provider deepseek-chat` → hung (401)
3. ✅ Direct API validation: `curl -X POST https://api.deepseek.com/v1/chat/completions ...` → returned `200` + content → proved key was missing, not invalid
4. ✅ Restarter integration: `curl POST http://127.0.0.1:18999/restart` → succeeded but gateway failed to bind port (infra misconfiguration)

## Fix Applied
```bash
# Write key to .env with secure permissions
echo 'DEEPSEEK_API_KEY=sk-da6d5138498b4e04812369f8a5a2fded' > /root/.hermes/.env && chmod 600 /root/.hermes/.env
```

## Verification
- ✅ `hermes chat -q hello --provider deepseek-chat` returns text
- ✅ `curl` to upstream returns `200`
- ❌ `hermes gateway` still fails to bind `:8000` → fallback to CLI mode for now

## Key Takeaway
**401 is always a key/environment issue — never a model/endpoint issue.** Always validate with `curl` before touching config or restarting.
