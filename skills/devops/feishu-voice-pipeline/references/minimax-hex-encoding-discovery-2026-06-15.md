# MiniMax TTS hex 编码发现（2026-06-15）

## 问题

一整个上午（5小时+），所有 MiniMax TTS 生成的语音在飞书播放全是沙沙噪音。ffprobe、ffmpeg exit code、文件大小检查全部正常——只有端到端播放能发现问题。

## 根因

MiniMax TTS API 的 `data.audio` 字段是 **hex 编码的标准 MP3**，不是 base64。

```python
# API 请求
audio_setting: {"format": "mp3", "sample_rate": 16000, "channel": 1}

# 响应中 data.audio 开头
"4944330400000000086a54585858..."  

# ❌ 错误解码（一直用到发现前）
raw = base64.b64decode(data["data"]["audio"])
# → e3de38df7d38d34d...  (乱码，非任何标准格式)
# → file 命令: "data"
# → ffmpeg -f s16le 强制当 raw PCM 处理
# → 转换"成功"但全是噪音

# ✅ 正确解码
mp3 = bytes.fromhex(data["data"]["audio"])
# → 49443304... = "ID3" (MP3 ID3v2 标签头)
# → 标准 MP3 文件，ffmpeg 自动检测即可
```

## 为什么这么久才发现

1. **`file` 命令显示 `data`**：base64 解码后的乱码当然不是任何格式，但被误读为"raw PCM 无容器头"
2. **ffmpeg `-f s16le` 不报错**：强行把任意二进制当 PCM 解释，ffmpeg 照单全收，只是输出全噪音
3. **中间验证全部通过**：文件大小正常、ffprobe 显示有效时长、采样非零——全部通过
4. **Hex 前缀欺骗**：base64 解码后的前几个字节 `e3de38df` 看起来像正常数据，不像明显乱码

## 关键线索

`data.audio` 字段是纯 hex 字符（`[0-9a-fA-F]+`）。如果当初先检查一下字符集，几秒钟就能发现。

```python
import re
audio_str = data["data"]["audio"]
is_hex = bool(re.match(r'^[0-9a-fA-F]+$', audio_str[:100]))
# True → hex 编码！
```

## 链式影响

这个根因导致了一系列无效修复：

| 修复尝试 | 基于的错误假设 | 实际 |
|----------|---------------|------|
| `-f s16le` 强制 PCM | "输出是无容器头 raw PCM" | 输入是乱码 |
| AAC → MP3 fallback | "AAC 编码器对某些数据崩溃" | AAC 在编码噪音 |
| fsync 落盘 | "竞态导致文件不完整" | 有用但非根因 |
| mid[:20] 去重 | "文件覆盖冲突" | 有用但非根因 |
| Opus 直出 | "飞书 AAC 解码失败" | 部分正确但输入仍是乱码 |

## 教训

1. **先验证输入**：拿到外部 API 数据，第一件事确认格式——别假设
2. **端到端测试**：不能只看中间产物的技术指标，必须验证最终用户体验
3. **Hex 检测**：字符串全是 `[0-9a-fA-F]` → 大概率 hex 编码
