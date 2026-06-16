# 2026-06-15 语音管道连环故障复盘

## 表层症状

1. 老唐凌晨5:20-5:30发语音，收到的回复**语音无内容**（0字节空文件）
2. 同一语音被重复处理**10次**，每分钟死循环
3. 上午10:27再次测试，语音回复仍然空内容
4. 上午10:35修复后再次测试，新语音回复仍然空内容

## 根因链（共6个）

### 根因1: ffmpeg输出0字节文件未检查
- MiniMax TTS返回了有效PCM数据（113KB），但ffmpeg PCM→AAC转换输出0字节
- 脚本不检查输出文件大小，直接读取0字节文件发给飞书API
- 飞书返回HTTP 400（不接受空音频）
- 修复：输出文件大小检查（>100字节）+ 重试

### 根因2: 异常不更新state导致死循环
- TTS/发送环节抛异常后，`last_processed_msg_id` 未更新
- 下一分钟cron重新扫描到同一消息，再次处理，再次失败
- 凌晨5:20-5:30连续10次（同一消息 `om_x100b6ddb081714a0b2b0c07c5a9abd6`）
- 修复：except块中也更新state

### 根因3: mid[:12]截断冲突
- 三条不同消息的mid前缀完全相同：`om_x100b6dc2`
  - `om_x100b6dc27ef828a0c4cdf092e93bab1`
  - `om_x100b6dc200f720b4c1e00afca18f456`
  - `om_x100b6dc2114524b8c35be6124aabb19`
- `raw_om_x100b6dc2.pcm` 被反复覆盖，新旧消息TTS数据互相踩踏
- 修复：`mid[:12]` → `mid[:20]`

### 根因4: PCM写入未fsync
- `f.write(pcm_bytes)` 后数据可能仍在OS缓冲区，ffmpeg随即读取
- 偶发读到不完整/空数据 → `Invalid data found when processing input`
- 修复：`f.flush() + os.fsync(f.fileno())`

### 根因5: ffmpeg AAC编码器对特定PCM数据崩溃 🔴
- **关键发现**：同一PCM文件，WAV/MP3输出成功，AAC输出失败
- 症状：exit code 234，`Invalid argument`，`Nothing was written into output file, because at least one of its streams received no packets`
- 测试对比：
  - `ffmpeg -f s16le ... -c:a aac → output.m4a` ❌ 0 bytes
  - `ffmpeg -f s16le ... -b:a 64k → output.mp3` ✅ 53KB
  - `ffmpeg -f s16le ... → output.wav` ✅ 203KB
- 根本原因：ffmpeg原生AAC编码器(libavcodec aac)的bug，对某些振幅/频率组合的PCM数据编码失败
- 修复：AAC(2次重试) → **MP3 fallback**

### 根因6: 函数返回值路径不匹配
- `pcm_to_audio()` 返回 `.m4a` 或 `.mp3`，但脚本用硬编码的 `ogg_path`（`.ogg`）去打开文件
- 症状：`[Errno 2] No such file or directory: '/tmp/tts_output/reply_om_x100b6dc2d1c09490.ogg'`
- 实际文件存在：`reply_om_x100b6dc2d1c09490.m4a` (22KB)
- 修复：用函数返回值 `audio_file` 替代 `ogg_path`

## 最终脚本修复清单

| # | 修复点 | 位置 | 版本 |
|---|--------|------|------|
| 1 | `pcm_to_audio()` AAC→MP3双保险 | voice_auto_transcribe.py | v4 |
| 2 | except块更新state防死循环 | main() | - |
| 3 | `mid[:12]` → `mid[:20]` | main() | - |
| 4 | `f.flush() + os.fsync()` | main() | - |
| 5 | 用函数返回值替代硬编码路径 | main() | - |
| 6 | Hermes TTS降级方案 | 备用 | 文字回复时 |

## MiniMax TTS 格式真相

- API请求 `format: "mp3"` / `"pcm"` / `"wav"` 返回的数据**完全相同**（前80字节hex一致）
- 全为无容器头的编码数据，`file` 命令识别为 `data`
- ffmpeg 必须 `-f s16le` 强制解析（自动检测100%失败）
- **`format: "mp3"` 不返回标准MP3！**

## Hermes TTS 降级方案

当MiniMax管道ffmpeg持续失败时，可用Hermes内置TTS：
```python
text_to_speech(text="...")
# MP3 → ffmpeg转AAC（标准MP3输入，转换可靠）
ffmpeg -y -i tts_*.mp3 -c:a aac -b:a 32k -movflags +faststart output.m4a
```

## 飞书语音不能自动播放

飞书客户端**产品设计**限制，语音消息需手动点击播放，非技术问题。无论格式Opus/AAC/MP3均不自动播放。
