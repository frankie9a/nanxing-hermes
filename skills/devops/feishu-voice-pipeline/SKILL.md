---
name: feishu-voice-pipeline
description: 飞书双边语音管道：飞书语音→ASR转写→LLM推理→TTS合成→飞书语音回复
triggers:
  - feishu voice
  - voice message
  - ASR transcribe
  - TTS synthesis
  - MiniMax TTS
  - Volcano ASR
  - 语音转写
  - 语音回复
  - voice pipeline
---

# 飞书双边语音管道

## 架构

```
老唐飞书语音 → Webhook(秒级) / Cron(兜底)
     ↓
  火山ASR → DeepSeek推理 → MiniMax TTS(hex→MP3) → ffmpeg Opus OGG
     ↓                                                    ↓
  飞书事件订阅                                    msg_type=media(视频,自动播放)
  (http://1.12.253.209/feishu/events)             或 msg_type=audio(语音,手动播放)
  
防护：ASR超时跳过 | 发送间隔≥60s | 单消息全局一次 | mid[:20]唯一路径 | fsync落盘
```

## 环境依赖

| 组件 | 位置 | 说明 |
|------|------|------|
| 火山ASR Key | `ba3d7a50-...` | 豆包录音文件识别2.0 (bigmodel) |
| DeepSeek Key | moon-bridge config | `/home/agentuser/.moon-bridge/config.yml` |
| MiniMax Key | `sk-cp-...` | TokenPlan Max, model=speech-01-hd |
| HTTP托管 | nginx `/asr/` → `127.0.0.1:18888` | 火山下载音频用 |
| 音频缓存 | `/tmp/asr_audio_serve/` | MP3文件，18888端口提供 |

## 关键坑位

### 1. 火山ASR响应格式：无status字段
火山submit返回空JSON `{}`（正常），query响应**不再有status字段**，直接返回`result.text`。
```python
status = result.get("status", "")
text = result.get("result", {}).get("text", "").strip()
if status == "done" or text:  # text存在即完成
    return text
```

### 2. MiniMax TTS模型名
不是`speech-01`。TokenPlan可用的是**`speech-01-hd`**。`speech-01`和`speech-02`都报2013。

### 3. 飞书语音file_key必须用开放API
lark-cli的`chat-messages-list`和`messages-mget`**不返回body**，只显示`[Voice: Ns]`。
必须调飞书单条消息API：
```
GET /open-apis/im/v1/messages/{msg_id}
```
响应`body.content`是JSON字符串，内含`file_key`和`duration`。

### 4. 飞书语音发送：必须 Opus OGG 格式 ⚠️

飞书 audio 消息 **只接受 `file_type=opus`**，且飞书按声明的类型解码，不是按内容自动识别。

**❌ 错误做法（2026-06-15 证伪）**：
- AAC/M4A 上传为 `file_type=opus` → 飞书按 Opus 解码 AAC 数据 → **播放全是沙沙噪音**
- MiniMax audio 用 base64 解码（应该是 hex）→ 乱码当 raw PCM → ffmpeg 不报错但输出全噪音
- 中间产物验证一切正常（ffprobe 显示有效音频、非零采样），但飞书解码失败

**✅ 正确做法**：MiniMax TTS → hex decode → 标准 MP3 → ffmpeg 转 **Opus OGG**：
```bash
# MiniMax 返回 hex 编码的 MP3，先 hex decode 保存为 .mp3
ffmpeg -i tts_output.mp3 \
  -c:a libopus -b:a 24k -application voip output.ogg
```

上传时声明 `file_type=opus`，内容为真正的 Opus OGG：
```python
file_type = "opus"       # 飞书只接受这个值
filename = "reply.opus"  # 与 file_type 一致
# 内容必须是 Opus 编码的 OGG 容器
```

**教训**：验证中间产物不够，必须端到端验证最终播放效果。

### 5. MiniMax TTS 返回 hex 编码 MP3 ⚠️⚠️⚠️

`data.audio` 字段是 **hex 编码** 的标准 MP3 文件（开头 `494433` = "ID3"），**不是 base64**。

```python
# ❌ 错误（2026-06-15 浪费一上午）
mp3_bytes = base64.b64decode(data["data"]["audio"])  # 乱码！
# → ffmpeg 用 -f s16le 硬当 PCM 处理 → 输出全是沙沙噪音
# → ffprobe 检查一切正常（有效时长、非零采样）→ 完全误导

# ✅ 正确
mp3_bytes = bytes.fromhex(data["data"]["audio"])  # 标准 MP3
```

`format: "mp3"` 返回 hex 编码的 MP3（带 ID3 标签）。`format: "wav"` 同样是 hex 编码。

**教训**：`file` 命令显示 `data` 不是"没有容器头"，而是解码方式错了。所有后续的 ffmpeg PCM 参数、AAC/MP3 fallback 策略都是基于错误输入前提的无效设计。

### 6. nginx多server块冲突
南星80端口有多个server块（default、mtb-dashboard、yuanyi）。
`mtb-dashboard.conf`绑定`server_name 1.12.253.209`会拦截IP直连。
location要加在**所有**80端口的server块中。

### 7. lark-cli 路径
cron环境中lark-cli在 `/home/agentuser/.npm-global/bin/lark-cli`，**不是** `.local/bin`。
cron wrapper必须包含 PATH：
```bash
export PATH="/home/agentuser/.npm-global/bin:/usr/local/bin:/usr/bin:$PATH"
```

### 11. ffmpeg 转换：MP3 → Opus OGG（飞书原生格式）⚠️

MiniMax 返回 hex 编码的 MP3（见 §5）。ffmpeg 自动检测即可，**不需要 `-f s16le`**。

```python
def mp3_to_opus(mp3_path, output_path):
    """MP3 → Opus OGG（飞书原生格式）"""
    base = output_path.rsplit('.', 1)[0]
    out = f"{base}.ogg"
    
    subprocess.run([
        "ffmpeg", "-y",
        "-i", mp3_path,           # MP3，ffmpeg 自动检测
        "-c:a", "libopus", "-b:a", "24k",
        "-application", "voip",
        out
    ], capture_output=True, timeout=10)
    
    if os.path.exists(out) and os.path.getsize(out) > 100:
        return out
    raise RuntimeError("Opus转换失败")
```

⚠️ 输入是标准 MP3 文件（有 ID3 头），不是 raw PCM。`-f s16le` 是错误用法——那是今天上午所有噪音的根源链条之一。`fsync` 仍然建议保留以防写入竞态。

### 12. 飞书发送空音频→HTTP 400 / 格式不匹配→沙沙噪音

**空音频**：发送0字节文件到飞书`/im/v1/files`时返回 `HTTP Error 400: Bad Request`。根因通常是上游ffmpeg转换输出0字节。

**格式不匹配**（更隐蔽）：ffmpeg 成功输出非零大小的 M4A/AAC 文件 → 上传飞书声明 `file_type=opus` → 飞书按 Opus 解码 AAC 数据 → 播放全是沙沙噪音。ffprobe 检查一切正常（有效时长、非零采样），**只有端到端播放才能发现**。

**修复**：① 检查输出文件大小 >100 bytes；② 必须输出真正的 Opus OGG，不依赖 AAC→MP3 fallback。

### 13. 异常处理必须更新state，防止死循环 ⚠️

当处理某条语音的**任何环节**抛出异常时（TTS失败、飞书400等），**必须**仍然更新`state["last_processed_msg_id"]`和`state["processed"]`。
否则下一分钟cron会重新处理同一条消息，陷入无限重试循环。

```python
try:
    # ... 正常处理流程 ...
    state["last_processed_msg_id"] = mid
    state["processed"].append(mid)
except Exception as e:
    print(f"  [{mid}] 错误: {e}")
    # ⚠️ 即使失败也记录，防止死循环
    state["last_processed_msg_id"] = mid
    state["processed"].append(mid)
```

典型案例：2026-06-15凌晨5:20-5:30，同一条语音因ffmpeg输出0字节导致飞书400，未更新state，重复处理10次。
```bash
lark-cli im +messages-resources-download \\
  --message-id om_xxx --file-key file_v3_xxx \\
  --type file --output ./voice.ogg
```
output需带文件名，仅目录会失败。

### 14. 飞书语音自动播放 → 视频media消息 ✅ 已解决

飞书 `msg_type: audio` **不支持自动播放**（客户端设计限制）。**但 `msg_type: media` 的视频消息支持自动播放**。

**方案**：Opus OGG 音频 + 静态封面图 → ffmpeg 合成 MP4 → 飞书 media 消息：

```bash
# 合成视频（音频 + 封面）
ffmpeg -y -loop 1 -i cover.png -i audio.ogg \
  -c:v libx264 -tune stillimage -pix_fmt yuv420p \
  -c:a aac -b:a 64k -shortest -movflags +faststart output.mp4
```

发送流程：① 上传封面图（`/im/v1/images`, `image_type=message`）获取 `image_key`；② 上传视频（`/im/v1/files`, `file_type=mp4`）获取 `file_key`；③ 发送 `msg_type: media`，content 含 `file_key` + `image_key`。

封面图预生成缓存（`/tmp/tts_output/cover.png`），640x360，深色背景+"南星语音"文字。

### 15. mid截断冲突：`mid[:12]` 导致不同消息共享临时文件 ⚠️

飞书消息ID格式为 `om_x100b6dcXXXXXXXXXXXXXXX`，前缀高度稳定。三条不同语音消息的 `mid[:12]` 可能完全相同（如 `om_x100b6dc2`），导致：
- PCM文件互相覆盖：`/tmp/tts_output/raw_om_x100b6dc2.pcm`
- 转换输出覆盖：`/tmp/tts_output/reply_om_x100b6dc2.ogg`
- **永久单文件路径**，不同消息的TTS结果相互踩踏

**修复**: `mid[:12]` → `mid[:20]`（消息ID总长~34字符，20位足够唯一）。

### 16. 文件写入后必须 os.fsync() ⚠️

`with open(... "wb") as f: f.write(data)` 关闭文件句柄后，数据可能仍在OS缓冲区中。紧接着调ffmpeg读取时，可能读到不完整/空数据。

**修复**: 必须在 `f.write()` 后显式落盘：
```python
with open(path, "wb") as f:
    f.write(mp3_bytes)
    f.flush()
    os.fsync(f.fileno())  # 强制数据写入磁盘
```

### 18. ASR超时/失败必须跳过语音回复 ⚠️

当火山 ASR 返回 `(转写超时)` 或 `(转写失败)` 时，**不得**继续生成语音回复。LLM 在无有效输入时会胡编内容（"主人你说什么呀"），TTS 转成语音发送就是对用户的垃圾轰炸。

```python
text = transcribe_volcengine(mp3_name)
if not text or text.startswith("(转写") or text.startswith("(语音为空"):
    # 跳过语音回复，只标记已处理
    state["last_processed_msg_id"] = mid
    state["processed"].append(mid)
    continue
```

**反面案例**：2026-06-15 凌晨，ASR 连续超时 → LLM 胡说 → TTS 轰炸 → 循环七八条空语音，用户暴怒"别拿我当白老鼠"。

### 19. 发送频率限制 ≥60s ⚠️

语音管道每分钟运行一次(cron)，但用户可能一秒钟发多条语音。不加频率限制会导致连续轰炸。

```python
now = time.time()
last_send = state.get("last_send_time", 0)
if now - last_send < 60:
    state["last_processed_msg_id"] = mid
    state["processed"].append(mid)
    continue  # 跳过，下个周期再处理
```

## 自动化

**⚠️ 当前模式（2026-06-16）：安全孵化阶段，cron 已停止，webhook 被动保留。详见 [`references/voice-pipeline-safe-incubation.md`](references/voice-pipeline-safe-incubation.md)。**

**Webhook（实时，推荐）**:

- **服务**: systemd `feishu-webhook.service`，端口 `8889`
- **代码**: `/home/agentuser/projects/livekit/webhook_server.py`（~40行，Python http.server）
- **Nginx**: `location /feishu/events` → `127.0.0.1:8889`（所有80端口的server块均需配置）
- **飞书配置**: 开放平台 → 事件订阅 → 请求网址 `http://1.12.253.209/feishu/events` → 订阅 `im.message.receive_v1`
- **处理**: 收到 audio 消息事件 → `subprocess.Popen` 调用 `voice_auto_transcribe.py`
- **URL验证**: webhook server 自动响应 `{"challenge": challenge}` 完成飞书验证

**Cron（兜底，保留）**:

- **脚本**: `/home/agentuser/projects/livekit/voice_auto_transcribe.py`
- **cron wrapper**: `/home/agentuser/projects/livekit/voice_cron.sh`
- **crontab**: `* * * * * /home/agentuser/projects/livekit/voice_cron.sh`

Cron 和 webhook 并行不冲突——webhook 秒级响应，cron 兜底处理漏掉的消息。

## 六、ASR 单向管道：飞书语音 → 火山ASR → 文本

> **吸收自 `voice-asr-pipeline`（原独立技能）。** 用于不需要TTS回复的单向转写场景。

### 全链路流程

```
飞书语音消息
  → 飞书 Open API 获取消息 body（含 file_key）
  → lark-cli +messages-resources-download 下载 Ogg
  → ffmpeg 转 MP3（16kHz mono）
  → 复制到 /tmp/asr_audio_serve/
  → 火山 API submit（http://1.12.253.209/asr/xxx.mp3）
  → 轮询 query 获取转写文本
```

### 步骤详解

#### 1. 获取语音消息的 file_key

飞书 `+chat-messages-list` 和 `+messages-mget` **不返回 body 字段**，必须调飞书 Open API：

```python
import os, json, urllib.request

APP_ID = "cli_a93ba58d92ba9cc6"
APP_SECRET = os.environ["FEISHU_APP_SECRET"]
MSG_ID = "om_xxx"

# 获取 token
req = urllib.request.Request(
    "https://open.feishu.cn/open-apis/auth/v3/tenant_access_token/internal",
    data=json.dumps({"app_id": APP_ID, "app_secret": APP_SECRET}).encode(),
    headers={"Content-Type": "application/json"})
token = json.loads(urllib.request.urlopen(req))["tenant_access_token"]

# 获取消息详情（含 body.content 中的 file_key JSON）
req2 = urllib.request.Request(
    f"https://open.feishu.cn/open-apis/im/v1/messages/{MSG_ID}",
    headers={"Authorization": f"Bearer {token}"})
body = json.loads(urllib.request.urlopen(req2))["data"]["items"][0]["body"]
file_key = json.loads(body["content"])["file_key"]
```

#### 2. 下载音频文件

```bash
lark-cli im +messages-resources-download \
  --message-id om_xxx \
  --file-key file_v3_xxx \
  --type file \
  --output ./voice.ogg
```

#### 3. 转换格式

```bash
ffmpeg -y -i voice.ogg -ac 1 -ar 16000 -sample_fmt s16 -b:a 64k voice.mp3
cp voice.mp3 /tmp/asr_audio_serve/voice_latest.mp3
```

#### 4-5. 提交与轮询火山ASR

详见 §7 火山ASR API参考。一键脚本见 `scripts/asr_transcribe.py`。

#### 陷阱

| # | 陷阱 | 说明 |
|---|------|------|
| A | 飞书消息API不返回body | 必须调飞书 REST API 获取消息详情 |
| B | 火山 submit 返回空 JSON | `{}` 是正常行为，任务 ID = X-Api-Request-Id |
| C | nginx server_name 拦截 | 多个80端口server块，location必须加在匹配的块中 |
| D | 18888端口冲突 | SearXNG Docker 占8888, 18888是规避方案 |
| E | data URI 不支持 | 能提交但永远processing，必须用公网HTTP URL |
| F | 音频格式要求 | MP3/16kHz/mono/16bit；Ogg Opus必须ffmpeg转换 |

## 七、火山ASR API 参考

> **吸收自 `volcano-asr`（原独立技能）。** 火山引擎豆包录音文件识别（BigModel）的底层API使用参考。

### 端点

| 操作 | Method | URL |
|------|--------|-----|
| 提交任务 | POST | `https://openspeech.bytedance.com/api/v3/auc/bigmodel/submit` |
| 查询结果 | POST | `https://openspeech.bytedance.com/api/v3/auc/bigmodel/query` |

### 认证

Header: `x-api-key: <api_key>` | 已配置 key: 环境变量 `VOLCANO_ASR_KEY`

### 提交请求体

```json
{
  "user": {"uid": "hermes"},
  "audio": {
    "url": "http://1.12.253.209/asr/audio.mp3",
    "format": "mp3",
    "codec": "raw",
    "rate": 16000,
    "bits": 16,
    "channel": 1
  },
  "request": {
    "model_name": "bigmodel",
    "enable_itn": true,
    "enable_punc": true,
    "enable_ddc": false,
    "show_utterances": true
  }
}
```

### 关键 Header

| Header | 值 | 说明 |
|--------|-----|------|
| `X-Api-Resource-Id` | `volc.seedasr.auc` | 固定值 |
| `X-Api-Request-Id` | 自定义 UUID | **任务标识**，submit 和 query 必须一致 |
| `X-Api-Sequence` | `-1` | 固定值 |

### 查询响应

```json
{
  "status": "done",
  "audio_info": {"duration": 7380},
  "result": {
    "text": "转写文本内容",
    "utterances": [{
      "start_time": 700,
      "end_time": 5140,
      "text": "文本",
      "words": []
    }]
  }
}
```

`status` 可能值：`processing` | `done` | `failed`

### 音频格式要求

- 格式：MP3（也支持 wav, pcm, ogg）
- 编码：codec=raw, rate=16000, bits=16, channel=1
- 文件需通过公网 HTTP URL 访问
- **不支持 data URI**（能提交但永远 processing）

### 支持的 request 参数

| 参数 | 类型 | 说明 |
|------|------|------|
| `enable_itn` | bool | 逆文本正则化（数字/日期格式化） |
| `enable_punc` | bool | 标点符号预测 |
| `enable_ddc` | bool | 对话角色分离 |
| `show_utterances` | bool | 返回分句结果和词级时间戳 |

### 音频托管方案对比

| 方案 | 结果 | 原因 |
|------|:--:|------|
| 南星公网端口 | ✅ | 安全组放行后直接可用 |
| 飞书云盘URL | ❌ | 需认证，火山下载不到真实音频 |
| data URI | ⚠️ | 能提交但永远processing |
| nginx反代(80→内部) | ✅ 可用 | 纯SSH方案，无需开安全组 |

### 完整提交脚本（不含飞书集成）

独立版 `asr_transcribe.py`（见 `references/volcano-asr-standalone.md`），用法：
```bash
python3 asr_transcribe.py /path/to/audio.ogg [--port 8899]
```

### 常见陷阱

1. **端口冲突**：8888被SearXNG Docker占用，换8899+并在腾讯云安全组放行
2. **飞书云盘链接不可用**：需cookie/认证，不是公开下载链接
3. **data URI不可靠**：火山接受提交但不返回结果
4. **lark-cli参数名**：用 `--page-size` 不是 `--limit`
5. **lark-cli消息列表**：语音消息可能不显示`msg_type: audio`
6. **submit返回空JSON**：正常！任务ID在 X-Api-Request-Id 请求头中

### 21. nginx `return` 在 server 级别优先于 location 匹配 ⚠️

Nginx 处理顺序：server 级别的 `return` 指令**先于** location 块匹配。当 default_server 中有 `return 301` 时，所有请求（包括期望被 location 匹配的 webhook 请求）都会被拦截返回 301。

```nginx
# ❌ 错误：return 在 server 级别，/feishu/events 永远匹配不到
server {
    listen 80 default_server;
    location /feishu/events { proxy_pass http://127.0.0.1:8889; }
    return 301 https://$host$request_uri;  # 先执行！
}

# ✅ 正确：return 放在 location / 内
server {
    listen 80 default_server;
    location /feishu/events { proxy_pass http://127.0.0.1:8889; }
    location / { return 301 https://$host$request_uri; }
}
```

排查方法：`curl -sI http://127.0.0.1/feishu/events` 返回 301 而非 JSON → 确认 server 级别 return。

`data.audio` 是 **hex 编码的 MP3**（字符集 `[0-9a-fA-F]+`，开头的 `494433` = "ID3"），不是 base64。

```python
# ✅ 检测方法
import re
is_hex = bool(re.match(r'^[0-9a-fA-F]+$', data["data"]["audio"][:100]))

# ✅ 正确解码
mp3_bytes = bytes.fromhex(data["data"]["audio"])

# ❌ 错误解码（浪费一上午的根因）
# mp3_bytes = base64.b64decode(data["data"]["audio"])
```

**链式误导**：base64 解码 → 乱码 → `file` 显示 `data` → 误判为"raw PCM 无容器头" → `-f s16le` 强制当 PCM → ffmpeg 不报错但输出全是噪音 → 所有后续修复（AAC fallback、MP3 fallback、重复调试）都是基于错误输入前提。

详见 `references/minimax-hex-encoding-discovery-2026-06-15.md`

## 八、参考文档索引

| 文件 | 来源 | 内容 |
|------|------|------|
| `references/minimax-hex-encoding-discovery-2026-06-15.md` | 本 skill | MiniMax hex 编码发现→浪费5小时全链路复盘 |
| `references/voice-pipeline-cascade-failure-2026-06-15.md` | feishu-voice-pipeline | 2026-06-15连环故障复盘（空语音→死循环→mid冲突→fsync） |
| `references/ffmpeg-silent-failure-incident-2026-06-15.md` | feishu-voice-pipeline | ffmpeg静默失败→空语音事件复盘 |
| `references/voice-pipeline-deployment.md` | feishu-voice-pipeline | 完整部署步骤(2026-06-15) |
| `references/tts-raw-pcm-pitfall.md` | feishu-voice-pipeline | MiniMax TTS raw PCM格式陷阱（已过时，hex 编码替代） |
| `references/volcano-api-reference.md` | **← voice-asr-pipeline** | 火山ASR API完整参考 |
| `references/volcano-asr-standalone.md` | **← volcano-asr** | 火山ASR独立使用参考（端口/安全组） |
| `references/volcano-asr-response-quirk.md` | hermes-production-ops | 火山API响应格式变体 |
| `scripts/asr_transcribe.py` | **← voice-asr-pipeline** | 飞书语音→ASR一键转写脚本 |
| `scripts/voice_auto_transcribe.py` | feishu-voice-pipeline | 自动化转写脚本（主脚本 symlink） |
