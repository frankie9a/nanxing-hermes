# 微光网络代理模式 — 南星网络出口

> 适用场景：南星（国内服务器）访问 GitHub/PyPI/HuggingFace 等境外服务超时或不稳定

## 核心模式

```
南星(国内,网络受限) → SSH → 微光(新加坡,网络通畅) → 下载 → scp → 南星
```

## 三步法

### 1. 微光端下载

```bash
ssh root@101.32.247.135 "pip3 download <package> -d /tmp/<dir>/"
ssh root@101.32.247.135 "pip3 download livekit-plugins-minimax-ai livekit-plugins-turn-detector -d /tmp/livekit-voice-plugins/"
```

### 2. SCP 回南星

```bash
scp -r root@101.32.247.135:/tmp/<dir>/ /tmp/<dir>/
```

### 3. 南星本地安装

```bash
pip install --no-index --find-links /tmp/<dir>/ <package>
```

## 已验证场景

| 场景 | 包数 | 大小 | 微光耗时 | 南星直连 |
|------|------|------|----------|----------|
| livekit-agents 核心 | 70 | ~200MB | 秒级 | 超时 |
| livekit-plugins (openai/deepgram/silero) | 78 | ~300MB | 秒级 | 超时 |
| livekit-voice-plugins (minimax/turn-detector) | 85 | ~500MB | 秒级 | 超时 |
| LiveKit Server 二进制 | 1 | 25MB | — | 老唐手动下载 |
| HuggingFace turn-detector 模型 | 1 | 162MB | 秒级 | 不可达 |

## HuggingFace 模型下载

```bash
ssh root@101.32.247.135 "python3 -c \"
from huggingface_hub import hf_hub_download
hf_hub_download('livekit/turn-detector', 'model_quantized.onnx', local_dir='/tmp/turn-detector-model')
\""
# scp 回南星 → 放入 ~/.cache/huggingface/hub/models--livekit--turn-detector/snapshots/main/
```

## 注意事项

- 微光下载的是**Linux x86_64**版本的wheel（与Windows pip download不同）
- SCP大文件时优先gzip压缩：`gzip -c file | ssh ... gunzip > target`
- 模型文件需放入正确的HF缓存路径，否则turn-detector插件无法找到
