# volc_proxy DeepSeek 调试全记录 (2026-06-08)

## 背景

Codex CLI v0.135 飞书端（cc-connect）报错：
```
stream disconnected before completion: stream closed before response.completed
```

全链路：飞书 CC-Bot → cc-connect → Codex CLI v0.135 → volc_proxy(:8791) → DeepSeek API

## 关键发现

### DeepSeek key 双份且不一致

| 位置 | Key 前缀 | 状态 |
|------|---------|------|
| volc_proxy systemd (ARK_API_KEY) | `sk-ae226992fe...` | ✅ 可用 |
| cc-connect env.conf (DEEPSEEK_API_KEY) | `sk-ae2431b44a...` | ❌ 401 失效 |

### volc_proxy SSE 格式正确但 Codex CLI 不认

- curl 测试：7 个 SSE 事件完整，格式符合 Responses API 规范
- Python httplib 测试：通过
- Codex CLI：6 次请求（初始+5 次重连）全部 200 OK，但 CLI 报 stream disconnected

### Codex CLI 请求特征

- 64KB 请求体（含 instructions + tools）
- `wire_api = "responses"`, `base_url = "http://127.0.0.1:8791"`
- 每次重试间隔 ~1-2 秒，16-18 秒后超时报错

## 尝试过的所有修复（全部无效）

| 版本 | 改动 | 结果 |
|------|------|------|
| v5 buffered | DeepSeek 直连，resp.read() 全量缓冲 | 15s 延迟 → 超时 |
| v6 streaming | 逐事件 flush | 首事件 0.94s(curl) 但仍失败 |
| v6 pyc 缓存 | 清除 `__pycache__`（旧字节码） | 无变化 |
| v7 headers-first | send_response 在 urlopen 前 | 无变化 |
| v10 Connection:close | 加 Connection: close | 无变化 |
| openai headers | 加 x-request-id + openai-version | 无变化 |
| HTTP/1.0 | protocol_version='HTTP/1.0' | ⏳ 未验证 |

## 结论

volc_proxy 的自研路径存在根本性兼容问题。curl 验证通过不能代表 Codex CLI Rust 二进制接受。

## 搜索发现的外部参考

- **CC Switch**（Windows GUI）：内置 Responses→Chat 转换 + 本地路由
- **Moon Bridge**（Go, ZhiYi-R）：Responses ↔ Anthropic Messages 双向转换，用 DeepSeek Anthropic 端点而非 Chat Completions
- CSDN/知乎多篇文章：Codex + DeepSeek 需要协议转换层，直接设 base_url 会导致格式不兼容

## 当前状态

- volc_proxy v11 (HTTP/1.0) 已部署，未验证
- Moon Bridge 因网络问题未成功安装
- 飞书端仍不可用
