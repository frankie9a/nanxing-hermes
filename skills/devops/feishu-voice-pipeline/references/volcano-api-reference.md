# 火山引擎豆包录音文件识别 API 参考

> 吸收自 `voice-asr-pipeline`（原独立技能）。本文件由 `hermes-production-ops/references/volcano-asr-response-quirk.md` 补充响应格式变体信息。

## 端点

| 操作 | Method | URL |
|------|--------|-----|
| 提交任务 | POST | `https://openspeech.bytedance.com/api/v3/auc/bigmodel/submit` |
| 查询结果 | POST | `https://openspeech.bytedance.com/api/v3/auc/bigmodel/query` |

## 认证

Header: `x-api-key: <api_key>`  
已配置 key: 环境变量 `VOLCANO_ASR_KEY`

## 提交请求体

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

## 关键 Header

| Header | 值 | 说明 |
|--------|-----|------|
| `X-Api-Resource-Id` | `volc.seedasr.auc` | 固定值 |
| `X-Api-Request-Id` | 自定义 UUID | **任务标识**，submit 和 query 必须一致 |
| `X-Api-Sequence` | `-1` | 固定值 |

## 提交响应

**正常返回空 JSON `{}`**（HTTP 200）。任务 ID = `X-Api-Request-Id`。

## 查询响应

```json
{
  "status": "done",
  "audio_info": {"duration": 7380},
  "result": {
    "text": "转写文本内容",
    "utterances": [
      {
        "start_time": 700,
        "end_time": 5140,
        "text": "转写文本内容",
        "words": [...]
      }
    ]
  }
}
```

`status` 可能值：`processing` | `done` | `failed`

## 音频格式要求

- 格式：MP3（也支持 wav, pcm, ogg 等）
- 编码参数指定：codec=raw, rate=16000, bits=16, channel=1
- 文件需通过公网 HTTP URL 访问
- **不支持 data URI**（能提交但永远 processing）

## 支持的参数

| 参数 | 类型 | 说明 |
|------|------|------|
| `enable_itn` | bool | 逆文本正则化（数字/日期格式规范化） |
| `enable_punc` | bool | 标点符号预测 |
| `enable_ddc` | bool | 对话角色分离 |
| `show_utterances` | bool | 返回分句结果和词级时间戳 |
| `vad_segment` | bool | VAD 分段 |
| `enable_speaker_info` | bool | 说话人识别 |
