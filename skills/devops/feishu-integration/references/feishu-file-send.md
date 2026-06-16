---
name: feishu-file-send
description: "Send file attachments (.docx, .pdf, .xlsx, images, etc.) through Feishu/Lark chat using direct Feishu Open API calls. Use when the built-in send_message tool cannot deliver file attachments (MEDIA) for the feishu platform."
---

# Feishu File Attachment Sending

## When to Use

Use when you need to send a file (Word doc, PDF, spreadsheet, image, etc.) to a Feishu chat, because Hermes' built-in `send_message` with `MEDIA:` prefix does **not** support native file delivery for the Feishu platform (it only mirrors text).

## Workflow

### 1. Get Feishu Credentials

The `.env` file may be at `~/.hermes/profiles/wg2/.env`, but `grep` may fail due to directory remapping. **Preferred method**: read the config.yaml for app_id hints, then fetch credentials from environment variables directly:

```bash
# Method A: via environment (most reliable, works when running inside the agent process)
python3 -c "import os; print(os.environ.get('FEISHU_APP_ID', 'NOT_SET'))"
python3 -c "import os; print(os.environ.get('FEISHU_APP_SECRET', 'NOT_SET'))"

# Method B: from the profile's .env file (may fail if path is remapped)
grep -oP 'FEISHU_APP_ID=\\K.*' ~/.hermes/profiles/wg2/.env
grep -oP 'FEISHU_APP_SECRET=\\K.*' ~/.hermes/profiles/wg2/.env

# Method C: debug the actual profile path
python3 -c "
import sys; sys.path.insert(0, '/home/agentuser/.hermes/hermes-agent')
from hermes_constants import get_hermes_home
print('Hermes home:', get_hermes_home())
"
```

### 2. Get Tenant Access Token

```bash
curl -s -X POST 'https://open.feishu.cn/open-apis/auth/v3/tenant_access_token/internal' \
  -H 'Content-Type: application/json' \
  -d '{"app_id":"<APP_ID>","app_secret":"<APP_SECRET>"}'
```

Response: `{"code":0,"tenant_access_token":"t-g1044qacJ2SLTKRYI44QW4XKFM2MRJXLMERDYIRB","expire":3640}`

### 3. Upload File to Feishu IM (Message Attachment)

Use the **IM file upload** endpoint (NOT Drive — Drive upload is for permanent storage and has a different API):

```bash
curl -s -X POST 'https://open.feishu.cn/open-apis/im/v1/files' \
  -H 'Authorization: Bearer <TOKEN>' \
  -F 'file_type=stream' \
  -F 'file_name=<filename.docx>' \
  -F 'file=@<local_file_path>'
```

Response: `{"code":0,"data":{"file_key":"file_v3_00114_xxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"}}`

### 4. Send File Message to Chat

Get the chat_id from `~/.hermes/profiles/wg2/channel_directory.json` or use the known home channel.

```bash
curl -s -X POST 'https://open.feishu.cn/open-apis/im/v1/messages?receive_id_type=chat_id' \
  -H 'Authorization: Bearer <TOKEN>' \
  -H 'Content-Type: application/json' \
  -d '{
    "receive_id": "<CHAT_ID>",
    "msg_type": "file",
    "content": "{\"file_key\":\"<FILE_KEY>\"}"
  }'
```

## Important Details

- **`msg_type` must be `"file"`** — not `"image"` or any other type
- **`file_key` comes from step 3** (IM upload), NOT the `file_token` from Drive upload
- **Token expires in ~3640 seconds** (~60 min); re-fetch if needed
- **Chat ID**: For the current user's DM, check `channel_directory.json` or config.yaml (`FEISHU_HOME_CHANNEL`)
- **File size**: The file gets uploaded to Feishu's message attachment storage, not permanent Drive — no need to create share links

## Pitfalls to Avoid

1. ❌ **Don't use Drive upload** (`drive/v1/files/upload_all`) for messaging — you get a `file_token`, but messaging needs a `file_key` from the IM upload endpoint
2. ❌ **Don't mis-declare file size** — `upload_all` requires accurate `size` param; the IM endpoint handles it automatically
3. ❌ **Don't forget to escape JSON** — the `content` field in step 4 needs escaped quotes: `{\"file_key\":\"...\"}`
4. ❌ **Don't use `send_message` with MEDIA for feishu** — it will warn "MEDIA attachments were omitted for feishu"
