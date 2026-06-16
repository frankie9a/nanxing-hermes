# 火山ASR 独立使用参考

> 吸收自 `volcano-asr`（原独立技能，`mlops/` 分类）。不含飞书集成，适用于任意音频文件的 ASR 转写。

## 前置条件

| 组件 | 说明 |
|------|------|
| `ffmpeg` | 音频格式转换（Ogg Opus → MP3） |
| Volcano API Key | `x-api-key` 头，火山控制台获取 |
| HTTP文件托管 | 南星公网端口（8888/8899等），火山需要公网URL拉音频 |
| lark-cli | 下载飞书语音消息，`+messages-resources-download` |

## 完整流程

```
音频文件 → ffmpeg 转 MP3 (16kHz/mono/64kbps)
  → python3 -m http.server 8899 (公网托管)
  → POST /api/v3/auc/bigmodel/submit (提交任务)
  → POST /api/v3/auc/bigmodel/query (轮询结果)
  → 返回转写文本
```

### Step 1: 音频转换
```bash
ffmpeg -y -i input.ogg \
  -ac 1 -ar 16000 -sample_fmt s16 \
  -b:a 64k output.mp3
```

### Step 2: HTTP托管
```bash
cd /tmp/asr_audio_serve && python3 -m http.server 8899
```

⚠️ **端口冲突**：南星8888端口被SearXNG Docker占用（`docker-proxy`）。使用时换8899或其他端口，并在腾讯云安全组放行。

**安全组操作**：腾讯云控制台 → 云服务器 → 安全组 → 入站规则 → 添加 `TCP:8899` 来源 `0.0.0.0/0`

### Step 3: 提交ASR任务
```bash
curl -X POST 'https://openspeech.bytedance.com/api/v3/auc/bigmodel/submit' \
  -H 'Content-Type: application/json' \
  -H 'x-api-key: <API_KEY>' \
  -H 'X-Api-Resource-Id: volc.seedasr.auc' \
  -H 'X-Api-Request-Id: <UUID>' \
  -H 'X-Api-Sequence: -1' \
  -d '{
    "user": {"uid": "hermes-nanxing"},
    "audio": {
      "url": "http://1.12.253.209:8899/audio.mp3",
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
  }'
```

**关键参数**：
- `X-Api-Request-Id`：用作后续查询的任务ID
- `model_name: "bigmodel"`：豆包录音文件识别模型2.0

### Step 4: 轮询结果
```bash
curl -X POST 'https://openspeech.bytedance.com/api/v3/auc/bigmodel/query' \
  -H 'Content-Type: application/json' \
  -H 'x-api-key: <API_KEY>' \
  -H 'X-Api-Resource-Id: volc.seedasr.auc' \
  -H 'X-Api-Request-Id: <UUID>' \
  -d '{}'
```

**状态**：
- `"status": "processing"` → 继续轮询
- `"status": "done"` → 取 `result.text`
- 通常10秒内完成。轮询间隔建议2秒，最长60秒超时。

## 方案对比（音频托管）

| 方案 | 结果 | 原因 |
|------|:--:|------|
| 南星公网端口 | ✅ | 安全组放行后直接可用 |
| 飞书云盘URL | ❌ | 需认证，火山下载不到真实音频 |
| data URI | ⚠️ | 能提交但一直processing，火山可能不支持base64内联 |
| nginx反代(80→内部) | ✅ 可用 | 纯SSH方案，无需开安全组 |

## 常见陷阱

1. **端口冲突**：8888被SearXNG Docker占用（`docker-proxy`监听），换8899+
2. **飞书云盘链接不可用**：飞书文件URL需要cookie/认证，不是公开下载链接
3. **data URI不可靠**：火山接受提交但不返回结果
4. **lark-cli参数名**：`+upload` 用 `--folder-token` 不是 `--folder`；需相对路径
5. **lark-cli消息列表**：用 `--page-size` 不是 `--limit`；语音消息可能不显示`msg_type: audio`
6. **音频格式**：必须16kHz MP3 mono。飞书原生Ogg Opus需ffmpeg转换
7. **submit返回空JSON**：正常行为！不要等submit响应里取task_id
