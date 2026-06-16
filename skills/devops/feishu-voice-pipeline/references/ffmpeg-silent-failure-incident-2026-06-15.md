# ffmpeg 静默失败导致空语音事件（2026-06-15）

## 现象

老唐反馈早上收到的语音回复"没有内容"。

## 根因链

```
MiniMax TTS 返回无容器头的编码数据（file命令识别为 data）
  → ffmpeg 偶发无法处理（间歇性输出0字节）
  → 0字节文件上传飞书 /im/v1/files
  → 飞书返回 HTTP 400: Bad Request
  → 异常被 catch 但 state 未更新
  → 下一分钟 cron 重新处理同一条消息
  → 死循环（5:20-5:30 共10次）
```

## 证据

### 日志片段（/tmp/voice_cron.log）
```
[2026-06-15 05:30:02.531819] 发现 1 条新语音
  [om_x100b6ddb...] ASR: 我是你的好朋友。
  [om_x100b6ddb...] LLM: 哎呀，是你呀！好久不见，想死我啦！
  [om_x100b6ddb...] 错误: HTTP Error 400: Bad Request
```

### 文件证据（/tmp/tts_output/）
```
-rw-rw-r-- 1 agentuser agentuser 113166 Jun 15 05:30 raw_om_x100b6ddb.pcm   ← MiniMax TTS正常（113KB）
-rw-rw-r-- 1 agentuser agentuser      0 Jun 15 05:30 reply_om_x100b6ddb.ogg  ← ffmpeg输出0字节
```

### MiniMax 数据格式分析
```
MiniMax API format:"mp3" 返回的 base64 解码后数据：
  first 16 bytes: e3de38df7d38d34d...
  $ file raw.pcm → "data"（无法识别为标准格式）
ffmpeg 用 -f s16le 指定格式时能处理，但偶发失败（exit 234, "Nothing was written into output file"）
```

### 复测结果
- 用同一个 PCM 文件手动复测 ffmpeg 转换**有时正常**（输出15-17KB M4A）
- 说明是**间歇性失败**，非数据损坏
- 间歇性原因：MiniMax 返回数据无标准容器头，ffmpeg 按 raw PCM 解析时偶尔因数据中的异常字节序列失败

## 修复（最终版，2026-06-15 10:28）

三重防护：

```python
def pcm_to_aac_m4a(raw_pcm, output_path):
    for attempt in range(3):
        # 策略1: 自动检测输入格式
        subprocess.run(["ffmpeg", "-y", "-i", raw_pcm, "-c:a", "aac", ...])
        if ok: return
        
        # 策略2: 回退到强制 s16le raw PCM
        subprocess.run(["ffmpeg", "-y", "-f", "s16le", "-ar", "16000", "-ac", "1", "-i", raw_pcm, ...])
        if ok: return
        
        time.sleep(1)
    raise RuntimeError("ffmpeg转换失败")

# 异常处理：失败也更新 state，防止死循环
except Exception as e:
    state["last_processed_msg_id"] = mid
    state["processed"].append(mid)
```

## 教训

1. ffmpeg 的 `subprocess.run()` 返回码不可信——exit_code=0 也可能输出 0 字节
2. 所有外部命令的输出文件都必须校验大小（>100 字节）
3. cron 循环任务必须考虑失败重试的幂等性——异常必须更新状态，否则死循环
4. MiniMax TTS 即使请求 `format: "mp3"`，返回的也不是标准容器格式，ffmpeg 需要尝试多种解码方式
5. 飞书不接受空音频文件上传（HTTP 400），可用于检测上游转换失败
