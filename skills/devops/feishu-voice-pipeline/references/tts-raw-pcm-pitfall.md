# MiniMax TTS Raw PCM 格式陷阱

## 现象

TTS API (`/v1/t2a_v2`) 请求 `format: "mp3"` 或 `format: "wav"`，返回的 base64 音频数据**不是标准容器格式**，而是 raw signed 16-bit little-endian PCM。

## 诊断

```bash
# file 命令显示 data（不是 MP3/WAV）
file /tmp/tts.mp3
# /tmp/tts.mp3: data

# hexdump 前16字节无标准容器头（无 ID3/RIFF）
xxd /tmp/tts.mp3 | head -3
# 00000000: e76e 3de3 ae3a db4d ...  (raw PCM采样值)
```

## ffmpeg 正确转换

```bash
# ❌ 错误：ffmpeg 无法识别容器格式
ffmpeg -i raw.pcm output.ogg
# → "Invalid data found when processing input"

# ✅ 正确：显式指定 raw PCM 参数
ffmpeg -f s16le -ar 16000 -ac 1 -i raw.pcm -c:a libopus -b:a 24k output.ogg
```

## TTS 请求参数

| 参数 | 值 | 说明 |
|------|-----|------|
| model | speech-01-hd | TokenPlan 唯一可用的TTS模型 |
| voice_id | male-qn-qingse | 青涩男声 |
| sample_rate | 16000 | 与飞书语音格式一致 |
| format | mp3 | 实际输出raw PCM |
| channel | 1 | 单声道 |

## 采样率一致性

TTS 请求的 `sample_rate` 必须与 ffmpeg 输入参数 `-ar` 一致。如果请求 32000 但 ffmpeg 用 16000，播放速度翻倍。

**推荐全程 16000Hz**：飞书语音 → ASR → TTS → 飞书语音，避免不必要重采样。

## 备选模型

| 模型 | TokenPlan | 结果 |
|------|-----------|------|
| speech-01 | ✅ | code=2013，不可用 |
| speech-02 | ✅ | code=2013，不可用 |
| **speech-01-hd** | ✅ | code=0，可用 |
