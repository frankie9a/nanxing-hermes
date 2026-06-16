# 飞书语音消息处理 Workflow

> 问题：飞书audio消息通过lark-cli shortcut获取时content被简化为`[Voice: Ns]`，丢失原始file_key。飞书API不自动返回transcription。

## 获取原始audio消息内容

```bash
# Step 1: 找到audio消息ID
lark-cli im +chat-messages-list --chat-id oc_xxx --as user --page-size 5 --sort desc

# Step 2: 用原生API获取完整body
lark-cli api GET "/open-apis/im/v1/messages/{message_id}" --as user

# 返回格式：{"data":{"items":[{"body":{"content":"{\"file_key\":\"...\",\"duration\":2000}"}}]}}
# 注意：无transcription字段，需外部STT
```

## 下载音频文件

```bash
cd /tmp
lark-cli im +messages-resources-download \
  --message-id om_xxx \
  --file-key file_v3_xxx \
  --type file \
  --as user \
  --output ./voice.ogg
```

## 音频格式

- 容器：Ogg
- 编码：Opus
- 采样率：16000 Hz
- 声道：Mono

## 当前阻塞

- **飞书API不暴露transcription**：需外部ASR（Gladia/火山引擎/Deepgram）
- **LiveKit Turn Detector已就绪**：多语言版模型(158MB)可在本地做话轮检测
- **MiniMax TTS已就绪**：可用于生成语音回复
