# Nanxing Disconnect Recovery — 7-Step Self Check

## Trigger
Feishu no response / HTTP 401 / "No messaging platforms enabled"

## 7 Steps
1. Process alive? Check hermes PID
2. Feishu connection? Check agent.log for "feishu connected"
3. .env credentials? Check FEISHU_APP_ID/SECRET etc (restore from .bak if missing)
4. Main provider? Check config.yaml — deepseek key may be expired
5. Key test: curl provider API **→ also verify endpoint matches key region (see [provider-endpoint-quirks.md](provider-endpoint-quirks.md))**
6. Fallback chain: verify each provider in chain is alive
7. Restart: kill PID, wait for auto-restart, verify reconnection

## Rules
- Backup before any change (cp file file.bak)
- Multi-line yaml edits via Python, not sed
- One change at a time
- Don't touch wg2 instance
- DeepSeek keys may expire — don't rely as sole provider
