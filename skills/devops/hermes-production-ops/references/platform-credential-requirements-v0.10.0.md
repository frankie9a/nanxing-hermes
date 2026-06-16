# v0.10.0 Platform Credential Requirements

Hermes v0.10.0 requires *all* credential fields to be present in `config.yaml` for any messaging platform to register channels.

| Platform | Required Fields |
|----------|-----------------|
| Feishu | `app_id`, `app_secret`, `verification_token`, `encrypt_key` |
| WeCom | `corpid`, `corpsecret`, `agentid` |
| Slack | `app_token`, `bot_token`, `signing_secret` |

💡 Validation script:
```bash
# For Feishu
grep -A10 'platforms:\s*feishu:' ~/.hermes/config.yaml | grep -E '^(app_id|app_secret|verification_token|encrypt_key):'
```

❌ Failure symptom: `INFO gateway.run: Channel directory built: 0 target(s)`