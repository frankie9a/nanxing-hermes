# Moon Bridge 部署记录 (2026-06-08)

## 背景

volc_proxy（Python 自写 ChatCompletions→Responses API SSE 翻译代理）在 v4-v11 的迭代中始终无法通过 Codex CLI v0.135 的流式解析。根因是 SSE 事件缺少 `sequence_number` 和 `type` 字段。

Moon Bridge（Go 实现，ZhiYi-R/moon-bridge）是社区验证的协议转换代理，使用 DeepSeek Anthropic 兼容端点而非 Chat Completions。

## 部署步骤

### 1. 安装 Go 1.26+
```bash
sudo snap install go --classic
export PATH=/snap/bin:$PATH
go version  # go1.26.3
```

### 2. 构建 Moon Bridge
```bash
cd /tmp
git clone --depth 1 https://github.com/ZhiYi-R/moon-bridge.git
cd moon-bridge
go build -buildvcs=false -o moon-bridge ./cmd/moonbridge
sudo cp moon-bridge /usr/local/bin/
```

⚠️ 若 GitHub TLS 不稳定，可用 tarball：
```bash
curl -sL --retry 3 -o moon-bridge.tar.gz \
  https://github.com/ZhiYi-R/moon-bridge/archive/refs/heads/main.tar.gz
tar xzf moon-bridge.tar.gz
cd moon-bridge-main
go build -buildvcs=false -o moon-bridge ./cmd/moonbridge
```

### 3. 配置
配置文件：`/home/agentuser/.moon-bridge/config.yml`

```yaml
mode: "Transform"
server:
  addr: "127.0.0.1:8790"

providers:
  deepseek:
    base_url: "https://api.deepseek.com/anthropic"
    api_key: "sk-ae226992fe0d45b581e7a1ea8bc33f49"
    version: "2023-06-01"
    offers:
      - model: deepseek-chat

models:
  deepseek-chat:
    context_window: 65536
    max_output_tokens: 8192

routes:
  deepseek-chat:
    model: deepseek-chat
    provider: deepseek

cache:
  mode: "off"
trace:
  enabled: false
```

### 4. systemd 服务
文件：`/etc/systemd/system/moon-bridge.service`

```ini
[Unit]
Description=Moon Bridge - Responses API to Anthropic Protocol Proxy
After=network.target

[Service]
Type=simple
User=agentuser
ExecStart=/usr/local/bin/moon-bridge -config /home/agentuser/.moon-bridge/config.yml
Restart=always
RestartSec=5
Environment=PATH=/snap/bin:/usr/local/bin:/usr/bin:/bin

[Install]
WantedBy=multi-user.target
```

### 5. Codex CLI 配置
`~/.codex/config.toml`:
```toml
[model_providers.deepseek]
base_url = "http://127.0.0.1:8790/v1"
env_key = "DEEPSEEK_API_KEY"
wire_api = "responses"
requires_openai_auth = false
```

⚠️ `DEEPSEEK_API_KEY` env var 必须设置（任意值即可），Moon Bridge 不验证 Authorization header。cc-connect 的 env.conf 已经设置了该变量。

### 6. volc_proxy 停用
```bash
sudo systemctl stop volc_proxy
sudo systemctl disable volc_proxy
```

## 验证

### curl 非流式
```bash
curl -X POST http://127.0.0.1:8790/responses \
  -H 'Content-Type: application/json' \
  -d '{"model":"deepseek-chat","input":"say hi","max_output_tokens":20}'
# → {"object":"response","status":"completed","output_text":"Hello!"}
```

### curl 流式 SSE
```bash
curl -N -X POST http://127.0.0.1:8790/responses \
  -H 'Content-Type: application/json' \
  -d '{"model":"deepseek-chat","input":"say hi","stream":true,"max_output_tokens":20}'
# → SSE 事件含 event: response.created, output_item.added, output_text.delta, response.completed
# 关键：每个事件都有 sequence_number 和 type 字段
```

### Codex CLI exec
```bash
cd /home/agentuser/projects
DEEPSEEK_API_KEY=dummy echo 'say hi' | codex exec
# → exit 0, "Hi", 无 stream disconnected
```

## SSE 格式对比：volc_proxy vs Moon Bridge

| 字段 | volc_proxy | Moon Bridge | 正确？ |
|------|------------|-------------|--------|
| `response.created` 事件 | ✅ | ✅ | |
| `type` 字段 | ❌ | ✅ `"type":"response.created"` | Moon Bridge |
| `sequence_number` | ❌ | ✅ `"sequence_number":1` | Moon Bridge |
| 数据包裹 | 扁平结构 | `{"response": {...}}` 嵌套 | Moon Bridge |
| `response.output_text.delta` | ✅ | ✅ | |
| `response.completed` | ✅ | ✅ | |
| Codex CLI 接受 | ❌ (6 次重连) | ✅ (exit 0) | Moon Bridge |

## 关键差异：DeepSeek 端点

| 代理 | 上游端点 | 协议 |
|------|----------|------|
| volc_proxy | `api.deepseek.com/v1/chat/completions` | Chat Completions |
| Moon Bridge | `api.deepseek.com/anthropic` | Anthropic Messages |

Moon Bridge 的 Anthropic 协议路径避免了 Chat Completions → Responses API 的手工翻译复杂度。

## DeepSeek API Key 说明

服务器上有两个 DeepSeek key：

| Key | 值 | 用途 | 状态 |
|-----|-----|------|------|
| `sk-ae226992fe0d45b581e7a1ea8bc33f49` | volc_proxy ARK_API_KEY | DeepSeek Anthropic 端点 | ✅ 可用 |
| `sk-ae2431b44a8d405b84318fa5b58b63fe` | cc-connect DEEPSEEK_API_KEY | DeepSeek Chat Completions | ❌ 返回 401 |

Moon Bridge 使用第一个 key（`sk-ae2269...`），在 config.yml 中直接配置。
