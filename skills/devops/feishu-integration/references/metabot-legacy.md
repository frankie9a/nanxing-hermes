# MetaBot Legacy Reference (Deprecated)

> Absorbed from the `metabot-ops` skill. MetaBot is the predecessor bridge system that was replaced by cc-connect. This reference preserves historical knowledge for reference.

## Service Overview (Historical)

MetaBot was a standalone Node.js service on the Nanxing server that bridged Feishu self-built apps with Codex CLI for IM-based AI coding agent interaction.

**Architecture (historical)**:
```
Feishu message → MetaBot (Node.js) → Codex CLI → ofox.ai/Kimi → Response
```

**Key paths (historical)**:
- Install dir: `/opt/metabot/`
- Config: `/opt/metabot/bots.json`
- Logs: `/opt/metabot/logs/`
- Work dir: `/opt/metabot/work/`

## Why MetaBot was deprecated

1. **Bridge layer complexity** — MetaBot added an unnecessary Node.js layer between Feishu and Codex CLI, increasing failure points
2. **Codex CLI calls could hang** — no proper timeout handling in the legacy setup
3. **Replaced by cc-connect** — single Go binary, no npm dependency chain, systemd daemon with structured logging and auto-restart

## Migration from MetaBot → cc-connect

The full migration path is covered in the parent `feishu-codex-bridge` SKILL.md. In summary:
1. Stop MetaBot process(es)
2. Install cc-connect binary
3. Reuse same Feishu app credentials (no new app needed)
4. Configure cc-connect with `type = "codex"` agent
5. Run `cc-connect daemon install --config ...` to deploy as systemd service
6. Verify WebSocket connection
7. Update any cron monitors tracking MetaBot to track cc-connect instead

## Historical Diagnostics (for reference)

### bots.json structure (no longer maintained)
```json
{
  "feishuBots": [
    {
      "name": "CC-Bot-NX02",
      "feishuAppId": "cli_xxx",
      "feishuAppSecret": "xxx",
      "engine": "codex",
      "codex": {
        "model": "openai/gpt-5.4-mini",
        "sandbox": "danger-full-access"
      }
    }
  ]
}
```

### Common historical issues

| Symptom | Likely Cause (Historical) |
|---------|--------------------------|
| Task timeout: `timeout waiting for child process to exit` | TASK_TIMEOUT_MS was 24h; Codex subprocess hung |
| `No adapters started successfully` | Feishu app not published or event not configured |
| `EADDRINUSE: address already in use 127.0.0.1:9100` | Old MetaBot process didn't fully exit |
| Feishu message received but no reply | Codex CLI not running, or model unreachable |
| Skill Hub empty, Feishu advanced capabilities unavailable | lark-cli skills not installed in `~/.codex/skills/` |

### Model switching (historical — cc-connect uses `/model` command)

To change the model used by MetaBot:
1. Edit `~/.codex/config.toml` — change `model_provider` and `model`
2. Edit `/opt/metabot/bots.json` — change `codex.model`
3. Restart MetaBot

## Relationship with other services (historical context)

| | Hermes Agent | MetaBot (deprecated) | cc-connect (current) |
|--|-------------|---------------------|---------------------|
| Function | General AI assistant | Coding-only agent bridge | Coding-only agent bridge |
| Model | Kimi / MiniMax / Bailian | Codex (ofox.ai) | Codex (ofox.ai) |
| Feishu app | 南星hermes02 | CC-Bot-NX02/NX03 | CC-Bot-NX02 |
| Users | 老唐 work account | 老唐 personal + work | 老唐 personal + work |
| systemd | hermes-nanxing.service | None (manual start) | cc-connect daemon |

Note: Hermes and cc-connect/metabot are completely independent and can run simultaneously.
