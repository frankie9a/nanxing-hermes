# 火山 ASR (豆包录音文件识别) 响应格式兼容

## 问题

火山 ASR `/api/v3/auc/bigmodel/query` 的响应格式有两种：

1. **status 模式**：`{"status": "processing"}` → `{"status": "done", "result": {"text": "..."}}`
2. **直接 text 模式**：无 `status` 字段，直接返回 `{"result": {"text": "..."}}`

## 根因

同一 API 端点在不同请求下可能走不同的处理路径（同步 vs 异步），导致响应字段不一致。

## 修复

轮询逻辑必须同时检查两种格式：

```python
result = json.loads(qresp.read())
status = result.get("status", "")
text = result.get("result", {}).get("text", "").strip()

if status == "done" or text:   # ← 兼容两种格式
    return text if text else "(语音为空)"
if status == "failed":
    return f"(转写失败: {result})"
```

## 关键参数

| 字段 | 说明 |
|------|------|
| `model_name` | `"bigmodel"` — 豆包录音文件识别模型2.0 |
| `enable_itn` | `true` — 逆文本正则化（数字/日期） |
| `enable_punc` | `true` — 标点预测 |
| `show_utterances` | `true` — 分句结果（含时间戳） |

## 音频格式

- 格式：MP3（`ffmpeg -ac 1 -ar 16000 -sample_fmt s16 -b:a 64k`）
- 转写延迟：7秒语音约 6-8 秒完成
- 最大轮询：建议 30 秒（15 次 × 2 秒间隔）
