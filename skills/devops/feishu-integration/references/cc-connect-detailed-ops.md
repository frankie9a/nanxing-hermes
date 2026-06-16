# cc-connect Detailed Operations Reference

> Absorbed from the `cc-connect` skill. This reference captures detail too granular for the parent `feishu-codex-bridge` SKILL.md — pitfalls, command reference, and advanced configurations.

## What it is

cc-connect bridges local AI coding agents to messaging platforms. It's a single Go binary — no npm dependency chains, no TTY workarounds, no path drift. Supports 12 platforms and 10+ agents including Codex CLI as a first-class agent.

GitHub: https://github.com/chenhg5/cc-connect

## Installation details

### Download

GitHub releases can be slow from China. Use wget with resume:

```bash
wget -c --timeout=60 -t 3 \
  "https://github.com/chenhg5/cc-connect/releases/download/v1.3.2/cc-connect-v1.3.2-linux-amd64.tar.gz" \
  -O /tmp/cc-connect.tar.gz
tar xzf /tmp/cc-connect.tar.gz
sudo mv cc-connect-v1.3.2-linux-amd64 /usr/local/bin/cc-connect
```

Fallback: `npm install -g cc-connect` (uses npm CDN, may be faster from some regions).

### Do NOT use /latest/download/ URL

The `/latest/download/` redirect URL often returns a 9-byte stub. Always use the versioned release URL.

### Tarball structure

The `.tar.gz` from releases contains a single ELF binary named `cc-connect-v1.3.2-linux-amd64` — NOT a directory. Extract with `tar xzf` then rename.

## Deployment — always use daemon mode

**Always use daemon mode for production.** Direct `cc-connect` runs log to stdout (unstructured) and have no crash recovery.

```bash
cc-connect daemon install --config ~/.cc-connect/config.toml --force
```

This creates a systemd user service. Benefits:
- Structured JSON logs at `~/.cc-connect/logs/cc-connect.log`
- Auto-restart on crash
- Survives terminal disconnect
- Log rotation (10 MB cap)

Key management commands:
```bash
cc-connect daemon status          # check running state
cc-connect daemon logs -n 50      # last 50 log lines
cc-connect daemon logs -f         # tail -f equivalent
cc-connect daemon restart         # apply config changes
cc-connect daemon stop            # stop without uninstalling
```

### ⚠️ Do NOT run cc-connect via terminal(background=true)

The `terminal(background=true)` tool wraps commands in `bash -lic` which buffers stdout. cc-connect logs go to a black hole — you'll see zero output and can't debug. After switching to `daemon install`, all logs are immediately visible via `daemon logs`.

### Manual start (dev only)

```bash
cc-connect
```

Successful startup log:
```
INFO  msg="feishu: bot identified" open_id=ou_xxx
INFO  msg="platform ready" project=codex-feishu platform=feishu
INFO  msg="engine started" project=codex-feishu agent=codex
INFO  msg="cc-connect is running" projects=1
[Info] connected to wss://msg-frontier.feishu.cn/ws/v2?...
```

## Pitfalls

### Dual bridge silent conflict 🔥

**Two bridges on the same feishu app silently race.** If claude-to-im and cc-connect both run, messages randomly hit one or the other. Classic symptom: user must send 2-3 messages before getting a response. There is no error, no log warning, and both processes appear healthy. The feishu WebSocket delivers messages to BOTH connections — first one wins, second one eats it silently.

**Fix**: kill old bridge (and all auto-restart mechanisms) BEFORE starting cc-connect. Check for cron jobs, systemd units, and `/tmp/start-cti.sh` that may resurrect the old daemon.

### `admin_from` open_id pitfall 🔥

**`/whoami` returns a SHORT internal ID (e.g. `5a8887af`) that CANNOT be used for `admin_from`.**

`admin_from` requires the full feishu open_id format (`ou_xxx`). To get the correct value:

```bash
# 1. Have the user send ANY message in feishu (e.g. "test")
# 2. Extract the open_id from logs:
cc-connect daemon logs -n 30 | grep 'audit: command' | grep -oP 'user_id=\Kou_[a-z0-9]+' | head -1
# or
cc-connect daemon logs -n 30 | grep 'message received' | grep -oP 'user=\Kou_[a-z0-9]+' | head -1
```

### `feishu bind` panic on missing config

`cc-connect feishu bind` crashes with `index out of range [-1]` if `~/.cc-connect/config.toml` doesn't exist. **Fix**: `mkdir -p ~/.cc-connect && touch ~/.cc-connect/config.toml` before running bind.

### Card callbacks

Set `enable_feishu_card = false` unless the feishu app has `card.action.trigger` callback configured. Without it, buttons (permission confirmations, provider switches) will timeout on the feishu client.

## Performance optimizations

```toml
# ✅ reaction when agent completes (recommended)
done_emoji = "Done"

# ✅ auto-reset session after idle (prevents context bloat)
reset_on_idle_mins = 60   # under [[projects]]
```

## Slash Commands (complete reference from v1.3.2 binary)

### Session Management
| Command | Description |
|---------|-------------|
| `/new [name]` | Create new session |
| `/list` | List all sessions |
| `/switch <number>` | Switch to session by number |
| `/delete <number>` | Delete session |
| `/name <number> <text>` | Rename session |
| `/history [n]` | Show last N messages |
| `/compress` | Compress context window |
| `/current` | Show current session info |
| `/stop` | Stop current execution |

### Model & Provider
| Command | Description |
|---------|-------------|
| `/model` | List available models (format: alias - model) |
| `/model switch <name>` | Switch model (e.g. `gpt-5.4`, `gpt-5.4-mini`) |
| `/mode [name]` | Switch agent mode (default/acceptEdits/plan/auto/yolo) |
| `/reasoning [level]` | Set reasoning intensity |
| `/provider list` | List configured providers |
| `/provider switch <name>` | Switch API provider at runtime |

### Admin Commands (require `admin_from`)
| Command | Description |
|---------|-------------|
| `/dir [path\|reset]` | View/switch working directory; `/dir -` goes back |
| `/shell <command>` | Execute shell command |
| `/restart` | Restart the agent |
| `/upgrade` | Upgrade cc-connect |
| `/config [get\|set\|reload]` | Manage configuration |

### Cron & Automation
| Command | Description |
|---------|-------------|
| `/cron add <min> <hour> <prompt>` | Schedule a cron job |
| `/cron list` | List scheduled jobs |
| `/cron del <id>` | Delete a job |
| `/cron enable/disable <id>` | Toggle job state |

### Info & Utility
| Command | Description |
|---------|-------------|
| `/whoami` | Get user ID (⚠ returns short ID, not suitable for admin_from) |
| `/status` | Show bot and session status |
| `/usage` | Token usage stats |
| `/help` | Show help |
| `/version` | cc-connect version |
| `/doctor` | Diagnostic check |
| `/skills` | List available skills |
| `/search <keyword>` | Search |
| `/tts [always\|voice_only]` | TTS mode toggle |
| `/lang [en\|zh\|auto]` | Switch language |
| `/memory [add\|global]` | Manage agent memory |
| `/workspace [init]` | Multi-workspace management |

## Related skills (for lookups)

- `lark-contact` — find feishu user open_id for `allow_from`
- `messaging-platform-configuration` — Hermes Agent's built-in messaging platform setup
