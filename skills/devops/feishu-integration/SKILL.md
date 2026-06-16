---
name: feishu-integration
description: >-
  Comprehensive Feishu (Lark) integration for AI agents. Covers IM bridge to Codex CLI
  (cc-connect / claude-to-im) for receiving Feishu messages in coding agents, AND
  document delivery pipeline (Markdown → Feishu Drive as editable docx) for business
  deliverables. Shared across lark-cli, auth identity patterns, and platform-specific
  restrictions.
version: 1.0.0
tags: [feishu, lark, integration, bridge, document, delivery, cc-connect, codex]
related_skills: [lark-shared, lark-drive, lark-im, docx-generation-markdown, codex-dispatch, codex]
---

# Feishu Integration

Two major integration workflows on the Feishu platform, sharing `lark-cli` auth, user identity convention (`--as user`), and platform-specific constraints:

1. **IM Bridge to Codex** — connect Feishu bot to Codex CLI for receiving commands via Feishu chat
2. **Document Delivery to Drive** — convert Markdown analysis to editable Feishu docx in 南星交付中心

---

## Shared Prerequisites

| Component | Install | Check |
|-----------|---------|-------|
| lark-cli | `npm install -g @larksuite/cli` | `lark-cli --version` |
| lark-cli auth | Per-environment setup | `lark-cli auth status` |

### Identity convention

**Always use `--as user`** when creating/uploading documents or performing identity-sensitive operations. This ensures:
- Documents appear in the user's Drive (not bot space)
- The user has full ownership, edit, and share permissions
- Operations are attributed to the human, not the bot

See `references/lark-cli-setup.md` from the `feishu-document-delivery` umbrella for installation and auth setup.

---

## Workflow A: IM Bridge to Codex (via cc-connect / claude-to-im)

Connect a Feishu bot (e.g., CC-Bot-NX02) to Codex CLI so users can interact with Codex via Feishu chat.

### Two implementations

| Implementation | Type | Status |
|---------------|------|--------|
| **cc-connect** | Go binary, systemd daemon | **Preferred** — structured logging, auto-restart |
| claude-to-im | Node.js legacy | Legacy fallback only |

### ⚠️ Critical: double bridge = message loss

Never run two bridge implementations simultaneously on the same Feishu app. Both connect to the Feishu WebSocket and race for messages — user sees "first message ignored, need to send 2-3 times".

**Before starting any bridge**:
```bash
pgrep -af "daemon.mjs|cc-connect" | grep -v snap | grep -v grep
```
Kill all bridge processes before starting a new one.

### Bridge A: cc-connect (preferred)

#### Install

```bash
wget -c --timeout=60 -t 3 \
  "https://github.com/chenhg5/cc-connect/releases/download/v1.3.2/cc-connect-v1.3.2-linux-amd64.tar.gz" \
  -O /tmp/cc-connect.tar.gz
tar xzf /tmp/cc-connect.tar.gz
sudo mv cc-connect-v1.3.2-linux-amd64 /usr/local/bin/cc-connect
```

**Do NOT use `/latest/download/` URL** — it may return a 9-byte stub. Always use versioned URL.

#### Deploy (systemd daemon)

```bash
mkdir -p ~/.cc-connect
# Create config first (see templates/cc-connect-config.toml)
cc-connect daemon install --config ~/.cc-connect/config.toml --force
```

Always use daemon mode for production. Direct `cc-connect` runs log to stdout (unstructured) with no crash recovery.

#### Pitfalls

- **`admin_from` open_id**: `/whoami` returns a SHORT internal ID (e.g. `5a8887af`) — do NOT use this. Extract the real `ou_xxx` open_id from `cc-connect daemon logs -n 30 | grep 'message received' | grep -oP 'user=\Kou_[a-z0-9]+'`.
- **`progress_style = "compact"`**: NOT supported on Feishu. Causes `SendPreviewStart failed` errors.
- **`feishu bind` panic**: crashes with `index out of range [-1]` if `~/.cc-connect/config.toml` doesn't exist.
- **Volcengine proxy `input.status`**: When Codex uses `wire_api = "responses"` with Volcengine proxy, proxy must unconditionally add `status: 'completed'` to all input items (not just resume).

#### Token optimization

In `~/.cc-connect/config.toml` → `[projects.platforms.options]`:
```toml
tool_messages = false      # disable tool progress cards
thinking_messages = false   # disable thinking process cards
```
~73% token savings on complex tasks.

### Bridge B: claude-to-im (legacy fallback)

Config.env uses plain `KEY=value` format (no `export`). Must use `set -a`:
```bash
set -a
source /home/agentuser/.claude-to-im/config.env
set +a
exec node /home/agentuser/.codex/skills/claude-to-im/dist/daemon.mjs
```

**Pitfall**: Without `set -a`, `CTI_CODEX_SKIP_GIT_REPO_CHECK` won't be exported and Codex fails with "Not inside a trusted directory".

### Switching between bridges

⚠️ Tell the user before switching. They may be actively using the bridge.

1. Stop current bridge
2. Verify clean: `pgrep -af "daemon.mjs|cc-connect"`
3. Check no leftover WS: `ss -tnp | grep feishu`
4. Start target bridge
5. Ask user to send test message, verify roundtrip in logs

### File attachments not working

If uploaded files/images don't reach Codex, the Feishu app is missing **`im:resource`** permission.

**Fix**: Feishu Developer Console → App → Permissions → add `im:resource` → publish new version.

### Codex side diagnostics

When the bridge is up but messages error on the Codex side:

```bash
# Check moon-bridge (current: 8790) — NOT volc_proxy (deprecated: 8791)
curl -s http://127.0.0.1:8790/v1/models
journalctl --user -u moon-bridge --since "5 min ago"

# Check cc-connect logs
journalctl --user -u cc-connect --since "5 min ago" | grep error
```

**Current architecture (2026-06-09+)**:
```
cc-connect → moon-bridge(:8790) → DeepSeek API (anthropic endpoint)
```
volc_proxy(:8791) is DEPRECATED. Do not attempt to start it.

Common moon-bridge errors:
- `404 unknown model` → model not in moon-bridge routes; update config.yml `routes` + `offers`
- `401 Authentication Fails` → API key expired; update via env var `DEEPSEEK_API_KEY`
- Model missing from list → add to `offers` + `models` + `routes` sections in config.yml

### Full reference

See `references/moon-bridge-ops.md` — Moon-bridge configuration, systemd service, and model management.
See `references/codex-memory-update-workflow.md` — Update Codex CLI memory files when environment changes (model/provider/proxy). Critical to prevent stale advice like "start volc_proxy".
See `references/cc-connect-detailed-ops.md` for complete command reference, slash commands, performance tuning, and advanced troubleshooting.
See `references/codex-bridge-ops.md` for Codex-side operations (volc_proxy, provider switching, health monitoring) — NOTE: volc_proxy portion is historical, moon-bridge is current.
See `references/cc-connect-deployment.md` for deployment and migration guide.
See `references/cc-connect-bridge.md` for bridge config and troubleshooting.
See `references/claude-to-im-deployment.md` for legacy bridge deployment.
See `references/codex-sandbox-diagnostics.md` for Codex sandbox diagnostics.
See `references/metabot-legacy.md` for MetaBot legacy reference.
See `references/codex-channel-comparison.md` for multi-channel comparison (VS Code SSH vs Feishu vs Claude Code).

### Scripts

- `scripts/volc_proxy.py` — Volcengine filter proxy
- `scripts/codex-health-check.py` — Bridge health monitoring
- `scripts/switch-provider.sh` — Provider switch for Codex + bridge sync

### Templates

- `templates/cc-connect-config.toml` — Working cc-connect config

---

## Workflow B: Document Delivery to Drive

End-to-end pipeline for converting Markdown content into business-ready Feishu online docx documents and uploading to the user's Drive.

### When to use

- A Markdown report/analysis needs to become an editable Feishu document
- The user must review, edit, or share the deliverable inside Feishu
- Output is >1 page or contains tables/structure unsuited to chat messages
- **Do NOT use for**: one-line answers, code snippets, ephemeral messages

### lark-cli 认证流程（device code 方式）

当认证过期或首次设置时，使用 device code 流程：

```bash
# 1. 发起登录（不等待）
lark-cli auth login --no-wait --domain drive,docs,wiki

# 2. 获取认证 URL 并生成 QR 码
URL=$(lark-cli auth qrcode --no-wait 2>&1 | grep -oP 'https://\S+')
lark-cli auth qrcode "$URL" -o /tmp/lark_auth_qr.png

# 3. 用户扫描二维码后，检查状态
lark-cli auth status
# 期望输出：Identity: user (已认证)
```

**关键参数**：
- `--no-wait`：非阻塞模式，生成 URL 后返回
- `--domain drive,docs,wiki`：指定需要访问的域名范围
- `--as user`：所有文件操作使用用户身份（非 bot）

**常见陷阱**：
1. **QR 码过期**：device code 有效期约 15 分钟，超时需重新生成
2. **认证状态显示 "未认证"**：用户可能未完成扫描，或扫描后未确认授权
3. **权限不足**：确保 lark-cli 应用有 `drive:drive` 和 `docx:document` 权限

### Target directory: 南星交付中心

**All documents go into `南星交付中心/` — never Drive root.**

Directory structure:
```
📁 南星交付中心/              YHpSfZyq4lhg5YdO4aOcBgNBnuH
├── 📁 日常报告/             S3NsfSOh7lV3IndxKGpcrlKDn7b  ← 天气、日报、周报
├── 📁 项目文档/             CoAvfp8CQlD7iVdJ0MzcWDdVnNe  ← 业务项目交付物
├── 📁 分析报告/             HwK0fdgEBlPIc4dQSQIcXvPHnke  ← 市场/竞品/技术分析
├── 📁 运维记录/             OfwAfKW0GlFAwHdaOsmceU9bnSf  ← 配置备份/故障记录
└── 📁 会议纪要/             LLafff4QflQ41BdDztlcYbhyn7k  ← 飞书会议总结
```

#### Routing rules

| Document type | Subdirectory | folder_token |
|--------------|-------------|--------------|
| 天气预报、日报、周报 | 日常报告 | S3NsfSOh7lV3IndxKGpcrlKDn7b |
| 业务项目交付物 | 项目文档 | CoAvfp8CQlD7iVdJ0MzcWDdVnNe |
| 市场分析、竞品分析、技术调研 | 分析报告 | HwK0fdgEBlPIc4dQSQIcXvPHnke |
| 配置备份、迁移报告、故障排查 | 运维记录 | OfwAfKW0GlFAwHdaOsmceU9bnSf |
| 飞书会议总结 | 会议纪要 | LLafff4QflQ41BdDztlcYbhyn7k |

### Workflow: Markdown → Feishu docx → Drive

```bash
# cd to the file's directory first (lark-cli requires relative paths)
cd /path/to/working/dir

# Upload to the correct subdirectory
lark-cli drive +import --type docx --file ./report.md \
  --folder-token "<SUB_FOLDER_TOKEN>" --as user
```

This single command uploads + converts to native Feishu docx + places in the correct folder.

### Common pitfalls

1. **"unsafe file path"** — lark-cli rejects absolute paths. Always `cd` first and use `./filename.md`.
2. **Import polling timeout** — Large files may time out. Use `+task_result` with the returned ticket.
3. **Forgetting `--as user`** — Bot-uploaded docs go to bot space, not the user's Drive.
4. **File naming** — Include date suffix for recurring reports (e.g., `广州天气预报-20260530.md`).
5. **Moving files** — Use `+move` with `--type` flag:
   ```bash
   lark-cli drive +move --file-token "<token>" --folder-token "<target>" --type docx --as user
   ```

### Full reference

See `references/lark-cli-limitations.md` — CLI usage limitations (path constraints, file size limits).
See `references/doc-delivery-advanced-workflow.md` — Advanced workflow with markdown-to-docx conversion and full pipeline.
See `references/document-delivery-workflow.md` — Complete document delivery closed-loop workflow.
See `references/feishu-integration-capabilities.md` — Feishu integration capability overview.
See `references/feishu-cli-installation.md` — Feishu CLI installation & binding guide.
See `references/md-to-feishu-drive.md` — **已吸收**：`md-to-feishu-drive` 技能的全部内容。含 `md-to-feishu-drive.sh` 脚本用法、文件夹 token 解析、PPTX 导入飞书 Slides 进阶用法、以及 `folder-token-resolution.md` 参考。

---

## Verification Checklist (any workflow)

- [ ] `lark-cli auth status` shows user identity as ready
- [ ] Single bridge process (no double instances)
- [ ] Test message roundtrip completes (for IM bridge)
- [ ] Document opens correctly in Feishu client (for delivery)
- [ ] Document appears in correct target folder (南星交付中心 subdirectory)

## Platform-specific restrictions

### WeCom vs Feishu

WeCom AI Bot WebSocket protocol does NOT support:
- Active message sending in group chats (`APP_CMD_SEND` → errcode 93006)
- `progress_style = "compact"` (Feishu-specific issue anyway)

When designing multi-platform integrations, use Feishu for active push (reports, alerts) and WeCom for passive response only.

### Voice message send workflow

To send an audio reply via Feishu (for voice pipeline integration):

```python
# 1. Upload opus ogg file
boundary = f"----Boundary{uuid.uuid4().hex[:16]}"
body = (
    f"--{boundary}\r\nContent-Disposition: form-data; name=\"file_type\"\r\n\r\n"
    f"opus\r\n"
    f"--{boundary}\r\nContent-Disposition: form-data; name=\"file_name\"\r\n\r\n"
    f"reply.ogg\r\n"
    f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"reply.ogg\"\r\n"
    f"Content-Type: application/octet-stream\r\n\r\n"
).encode() + ogg_bytes + f"\r\n--{boundary}--\r\n".encode()

POST /open-apis/im/v1/files  # → file_key

# 2. Send audio message
{
    "receive_id": CHAT_ID,
    "msg_type": "audio",
    "content": "{\"file_key\": \"...\"}"
}
POST /open-apis/im/v1/messages?receive_id_type=chat_id
```

**Critical**: The file MUST be real Opus OGG encoded content. Uploading MP3 as `file_type=opus` uploads successfully but the client plays static/0.00s.

lark-cli's `chat-messages-list` and `messages-mget` do **NOT** return the `body` field for audio messages — they only show `[Voice: Ns]`. To get the `file_key` needed for download, use the Feishu Open API single-message endpoint directly:

```
GET /open-apis/im/v1/messages/{msg_id}
Authorization: Bearer <tenant_access_token>
```

The response `body.content` is a JSON string containing `file_key` and `duration`.

For the full bilateral voice pipeline (ASR → LLM → TTS → voice reply), see `feishu-voice-pipeline` skill.

## Related skills

- `hermes-production-ops` — Server-level ops (backup, config management, restart procedures)
- `lark-shared` — lark-cli auth troubleshooting and setup
- `docx-generation-markdown` — Markdown to docx conversion tooling
