# LiveKit Agents 可行性评估

> 日期：2026-06-14 | 来源：老唐飞书需求

## 竞品对比

| 维度 | Niuma（牛马） | LiveKit Agents |
|------|:---:|:---:|
| 成熟度 | Demo，未开源 | 1.1万⭐，Apache-2.0，生产级 |
| 安装 | 无 | `pip install livekit-agents[...]` |
| 插件生态 | ❌ | 60+（STT/LLM/TTS自由组合） |
| 话轮检测 | 未提及 | 自研Transformer模型 |
| 电话集成 | ❌ | 原生SIP |
| 多Agent | ❌ | 原生handoff |
| MCP协议 | ❌ | 一行代码集成 |

## 技术架构

语音输入→STT→LLM推理→Agent执行→TTS播报，通过LiveKit Server(WebRTC)传输。

## 南星服务器资源结论

内存可用1.7G，LiveKit预估+200MB。南星够用。

## 现有覆盖

ASR（飞书闪电说）、LLM（微光M3+南星DP）、Agent执行（星火Codex）、TTS（飞书原生）均已覆盖。仅需飞书语音Webhook桥接。

## 验证进度（2026-06-15 更新）

| 阶段 | 状态 | 备注 |
|------|:---:|------|
| LiveKit Server v1.13.1 | ✅ 运行中 | 端口7880/7881，内存4.4MB |
| livekit-agents v1.6.0 | ✅ | venv: ~/livekit-venv |
| 插件 (openai/deepgram/silero) | ✅ | 微光下载→scp安装 |
| MiniMax TTS插件 | ✅ | 零新增成本，微光key复用 |
| Turn Detector (多语言) | ✅ | ONNX量化版158MB，支持中文 |
| API核心验证 | ✅ | Token/Room/Data通道全通 |
| STT选型 | ⬜ | 飞书ASR (零成本) vs Gladia |

## 关键教训

1. **pip跨平台wheel坑**：Windows上`pip download`产生`cp314-win_amd64` wheel，Linux装不了。必须从Linux环境下载。
2. **微光网络出口**：南星国内访问PyPI/HF超时，SSH到微光秒下。标准流程见`micro-light-network-proxy.md`。
3. **STT/TTS不要用Moon Bridge**：DeepSeek不提供语音服务，Moon Bridge代理无效。需真实API key或飞书ASR。

## 建议

P1: 飞书ASR桥接 → P2: 端到端语音对话验证
