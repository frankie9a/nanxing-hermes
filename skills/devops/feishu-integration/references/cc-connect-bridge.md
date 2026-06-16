# cc-connect Bridge Deployment & Migration

## What

cc-connect v1.3.2 is the feishu↔Codex bridge, replacing the deprecated claude-to-im-skill (v0.1.0). It is a Go single binary with systemd daemon management, no npm dependency chain.

## Why migrate

| Issue with claude-to-im | How cc-connect fixes it |
|-------------------------|------------------------|
| Node.js + npm dependency chain | Go single binary, zero deps |
| TTY fix (script wrapper) breaks on `npm update` | Direct CLI invocation, no TTY hack |
| Manual `nohup node daemon.mjs &` startup | `cc-connect daemon install` → systemd |
| No structured logging | JSON logs at `~/.cc-connect/logs/cc-connect.log` |
| SDK indirect Codex call | Direct `codex exec` invocation |
| 3 platforms only | 12 platforms |

## Quick Deploy

```bash
# 1. Download binary
curl -L -o /tmp/cc-connect.tar.gz \
  "https://github.com/chenhg5/cc-connect/releases/download/v1.3.2/cc-connect-v1.3.2-linux-amd64.tar.gz"
tar xzf /tmp/cc-connect.tar.gz
sudo mv cc-connect-v1.3.2-linux-amd64 /usr/local/bin/cc-connect

# 2. Config
mkdir -p ~/.cc-connect
cat > ~/.cc-connect/config.toml << 'EOF'
[[projects]]
name = "codex-feishu"
admin_from = "<user_open_id>"

[projects.agent]
type = "codex"

[projects.agent.options]
work_dir = "/home/agentuser/projects"
mode = "default"

[[projects.platforms]]
type = "feishu"

[projects.platforms.options]
app_id = "cli_xxx"
app_secret = "xxx"
domain = "https://open.feishu.cn"
enable_feishu_card = false
done_emoji = "Done"
EOF

# 3. Install as systemd daemon
cc-connect daemon install --config ~/.cc-connect/config.toml --force

# 4. Verify
cc-connect daemon status
cc-connect daemon logs -n 10
```

## Migration Checklist

1. [ ] Kill all claude-to-im/cti-daemon processes (`pgrep -af "daemon.mjs"`)
2. [ ] Disable old startup scripts (`mv /tmp/start-cti.sh /tmp/start-cti.sh.disabled`)
3. [ ] Update cron monitors to track `cc-connect daemon status` instead of `pgrep daemon.mjs`
4. [ ] Verify feishu app has `im:resource` permission (for file uploads)
5. [ ] Set `admin_from` to restrict privileged commands to the admin user
6. [ ] Set `done_emoji = "Done"` for visual confirmation
7. [ ] Test: send text message, send file attachment, verify response

## Key Config Options

| Option | Scope | Purpose |
|--------|-------|---------|
| `admin_from` | project | Comma-separated open_ids allowed to run `/shell`, `/dir`, `/restart`, `/upgrade` |
| `allow_from` | platform | Comma-separated open_ids allowed to chat with the bot (empty = all users) |
| `done_emoji` | platform | Feishu emoji reaction added when agent completes (e.g., `"Done"` → ✅) |
| `enable_feishu_card` | platform | Interactive cards (requires `card.action.trigger` callback in feishu app) |

## Troubleshooting

| Symptom | Likely Cause | Fix |
|---------|-------------|-----|
| First message not received | claude-to-im still running, two bridges competing | Kill old daemon, disable start scripts |
| "Not inside a trusted directory" | Codex needs `--skip-git-repo-check` in non-git dirs | Set `work_dir` to a git repo, or codex handles this via config |
| File uploads not working | Missing `im:resource` feishu app permission | Add in Feishu Developer Console → Permissions |
| Empty logs from daemon | Using `bash -lic` wrapper (buffered) | Always use `cc-connect daemon install`, not manual `nohup` |
| `progress_style = "compact"` error | Feishu doesn't support compact mode | Remove `progress_style` from config |
