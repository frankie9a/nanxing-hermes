# Feishu Voice → Volcano ASR Pipeline

> 飞书语音消息自动转写链路：下载 → 转码 → 托管 → 火山ASR → 文本
> 部署日期：2026-06-15 | 服务器：南星 (1.12.253.209)

## Architecture

```
飞书语音消息
  ↓ lark-cli +messages-resources-download
Ogg Opus 文件 (~24KB)
  ↓ ffmpeg -ac 1 -ar 16000
MP3 文件 (~80KB)
  ↓ python3 -m http.server 18888
nginx /asr/ → proxy_pass http://127.0.0.1:18888/
  ↓ HTTP GET (port 80, no auth needed)
Volcano ASR API (openspeech.bytedance.com)
  ↓ submit → poll query
转写文本
```

## API Details

### Volcano ASR (豆包录音文件识别模型2.0)

| Item | Value |
|------|-------|
| Submit URL | `POST https://openspeech.bytedance.com/api/v3/auc/bigmodel/submit` |
| Query URL | `POST https://openspeech.bytedance.com/api/v3/auc/bigmodel/query` |
| Auth Header | `x-api-key: <key>` |
| Resource Header | `X-Api-Resource-Id: volc.seedasr.auc` |
| Model | `bigmodel` |
| Audio format | mp3, 16kHz, mono, 16bit (`codec: raw`) |
| Submit response | `{}` (empty JSON — normal. Task ID = `X-Api-Request-Id` header) |
| Poll response | `{"status": "done", "result": {"text": "..."}}` |

### Audio Conversion (ffmpeg)

```bash
ffmpeg -y -i input.ogg -ac 1 -ar 16000 -sample_fmt s16 -b:a 64k output.mp3
```

Feishu voice messages are Ogg Opus, 16kHz mono. Convert to MP3 for Volcano API.

### Nginx Reverse Proxy

Added to **both** `/etc/nginx/sites-enabled/default` (for `_` fallback) **and** `/etc/nginx/sites-enabled/mtb-dashboard.conf` (for `server_name 1.12.253.209`):

```nginx
location /asr/ {
    proxy_pass http://127.0.0.1:18888/;
}
```

**Critical pitfall**: `mtb-dashboard.conf` has `server_name 1.12.253.209;` which intercepts IP-direct requests BEFORE the default server block. If you only add location to `default`, IP requests still 404. See [nginx-server-name-pitfall.md](./nginx-server-name-pitfall.md).

### File Serving

```bash
# Start (background)
cd /tmp/asr_audio_serve && python3 -m http.server 18888 &

# Health check
curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:18888/audio_xxx.mp3
```

### Feishu Voice Download

```bash
# List recent messages to find voice message_id
lark-cli im +chat-messages-list --chat-id <chat_id> --page-size 10

# Download voice file (voice messages show as msg_type=audio in raw Feishu API, 
# but lark-cli may not filter by type — check body for file_key)
lark-cli im +messages-resources-download --message-id <om_xxx> --file-key <file_key> --output /tmp/feishu_voice/
```

## Full Script

See `../scripts/asr_transcribe.sh` for end-to-end automation.

## Dependencies

| Component | Path/Port | Running |
|-----------|-----------|---------|
| python http.server | `0.0.0.0:18888` | background |
| nginx proxy | 80 → `location /asr/` → 18888 | system |
| Volcano API key | `ba3d7a50-...` | active |
| ffmpeg | `/usr/bin/ffmpeg` | installed |

## Recovery

```bash
# If http.server died
cd /tmp/asr_audio_serve && nohup python3 -m http.server 18888 > /dev/null 2>&1 &

# If nginx lost config
sudo cp /etc/nginx/backup-mtb-dashboard.bak.0615 /etc/nginx/sites-enabled/mtb-dashboard.conf
sudo systemctl reload nginx

# Verify full chain
curl -s -o /dev/null -w "%{http_code}" http://1.12.253.209/asr/audio_220f5a79.mp3
# → 200 means pipeline is healthy
```
