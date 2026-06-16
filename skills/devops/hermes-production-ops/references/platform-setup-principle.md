# Platform Registration Principle

## ✅ The Only Supported Way

All messaging platforms (Feishu, WeCom, Telegram, Discord, WhatsApp, etc.) **must be configured exclusively via `hermes gateway setup`**.

This is not optional. It is Hermes Agent's enforced configuration contract.

## ❌ Why Manual Editing Fails

- YAML is whitespace-sensitive: 1 extra space breaks parsing → platform ignored
- `config.yaml` is not validated at load time → silent failure
- Gateway starts but does not bind webhook → no port listening (`ss -tlnp | grep 8000` empty)
- No error in logs — just "no platform found"

## 🧩 What `hermes gateway setup` Does

1. Interactive credential collection (App ID/Secret/Token)
2. Automatic YAML generation with guaranteed syntax correctness
3. Field validation (e.g., checks for required `verification_token`)
4. Safe write to `~/.hermes/config.yaml`
5. Triggers gateway reload or prompts user to run `hermes gateway restart`

## 📜 When You Must Run It Again

- After any Hermes CLI upgrade (`pipx upgrade hermes-agent`)
- After any `hermes upgrade --force`
- After manually editing `config.yaml` (to recover from breakage)
- When platform stops responding (first diagnostic step)