# lark-cli Limitations & Workarounds

> Session reference: 2026-05-26 — Feishu CLI integration for Hermes Agent v0.14.0

## Path Handling

lark-cli **strictly requires relative paths** within the current working directory.

| What you try | Result | Fix |
|-------------|--------|-----|
| `--file /tmp/report.docx` | `unsafe file path` | `cd /tmp && lark-cli drive +upload --file ./report.docx` |
| `--output /tmp/out.docx` | `unsafe output path` | `cd /tmp && lark-cli auth qrcode ... -o ./out.png` |

**Rule of thumb:** always `cd` to the target directory first, then use `./filename`.

## Scope Requirements

| Capability | Required Scope | Auto-approved? |
|-----------|---------------|----------------|
| Upload file to Drive | `drive:file:upload` | Usually yes |
| Create docx | `docx:document:create` | Usually yes |
| Create slides | `slides:presentation:create` | Usually yes |
| Search docs/folders | `search:docs:read` | **Often NO** — requires admin approval |
| Read user mail | `mail:user_mailbox:readonly` | Usually requires admin |

**Workaround for missing search scope:** obtain `folder_token` directly via `drive +create-folder` or extract it from a known URL, then pass it explicitly.

## Authentication Flow

The device authorization flow has strict timing:

1. `lark-cli auth login --no-wait --json` → returns `device_code` + `verification_url`
2. Generate QR: `lark-cli auth qrcode "$URL" -o ./qr.png`
3. **Show QR to user immediately** — do NOT block waiting
4. After user confirms authorization: `lark-cli auth login --device-code "$CODE"`
5. **Device code expires in 600 seconds (10 min)**
6. **Each new `--no-wait` call invalidates the previous device code**

Do NOT call `--no-wait` multiple times in rapid succession — this creates a race where the user scans an already-invalidated QR.

## Slides API Limits

| Limit | Value |
|-------|-------|
| Max slides in `+create --slides` | 10 |
| Max total slides per presentation | No hard limit tested, but practical limit ~50 |
| Slide content format | XML string (`<slide><title>...</title><body>...</body></slide>`) |
| Image insertion | Use `<img src="@./local.png">` — lark-cli auto-uploads and replaces with file_token |

**Pattern for decks >10 slides:**
```bash
# Create first 10 slides
lark-cli slides +create --title "Deck" --slides '[...10 slides...]'
# Returns xml_presentation_id

# Append remaining slides one by one
lark-cli slides xml_presentation.slide create \
  --params '{"xml_presentation_id":"XXX"}' \
  --data '{"slide":{"content":"<slide>...</slide>"}}'
```

## Identity Modes

| Mode | Access | Risk |
|------|--------|------|
| `bot-only` | Tenant-level resources (groups, apps) | Safer; cannot access user personal files |
| `user-default` | User personal resources (Drive, Mail, Calendar) | Agent acts as the user; requires explicit trust |

For document delivery, `user-default` is required because `drive:file:upload` writes to the user's personal Drive.

## Error Codes Reference

| Error | Meaning | Fix |
|-------|---------|-----|
| `missing_scope` | Scope not granted | Re-auth with broader scopes or request admin approval |
| `unsafe file path` | Absolute path used | Use relative path after `cd` |
| `invalid chatid` (93006) | WeCom DM active-send uses wrong ID format | WeCom WebSocket replies work; active REST send needs open_userid |
| `device_code invalid` | Code expired or superseded | Restart auth flow, do not retry same code |

## Version Info

- lark-cli version tested: **1.0.41**
- Hermes Agent version: **v0.14.0**
- Node.js version: **v22.22.2**
