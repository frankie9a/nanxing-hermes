# Codex CLI 协议代理排障：volc_proxy → Moon Bridge 迁移

## 背景

Codex CLI v0.135 使用 OpenAI Responses API，DeepSeek 只提供 Chat Completions。需要中间代理做协议翻译。

## volc_proxy 失败根因

Python 自写代理，Chat Completions SSE → Responses API SSE 手工拼接。

**致命缺陷**：手工拼接的 SSE 事件缺少 `sequence_number` 和 `type` 字段：

```json
// volc_proxy 输出（Codex CLI 不认可）
{"id":"resp_xxx","object":"response","status":"in_progress"...}

// OpenAI/Moon Bridge 输出（Codex CLI 认可）
{"type":"response.created","sequence_number":1,"response":{"id":"","object":"response"...}}
```

| 维度 | volc_proxy | Moon Bridge |
|------|-----------|-------------|
| 实现 | Python 自写 | Go 社区维护 |
| 上游协议 | Chat Completions | Anthropic Messages |
| SSE sequence_number | ❌ | ✅ |
| SSE type 字段 | ❌ | ✅ |
| 工具透传 | 丢弃 tools | 14 tools 完整 |
| curl 验证 | ✅ | ✅ |
| Codex CLI 验证 | ❌ 6次重连 | ✅ exit 0 |

## Moon Bridge 部署要点

```bash
# 安装 Go 1.25+
snap install go --classic

# 编译
git clone https://github.com/ZhiYi-R/moon-bridge.git
cd moon-bridge && go build -buildvcs=false -o moon-bridge ./cmd/moonbridge

# 配置（DeepSeek Anthropic 端点）
providers:
  deepseek:
    base_url: "https://api.deepseek.com/anthropic"
    api_key: "sk-xxx"
```

## 关键架构差异

- volc_proxy：Codex CLI → volc_proxy → DeepSeek Chat Completions
- Moon Bridge：Codex CLI → Moon Bridge → DeepSeek **Anthropic 兼容端点**

Anthropic Messages API 比 Chat Completions 更接近 Responses API 语义，翻译质量更高。

## 部署步骤回顾

1. 编译 Moon Bridge → `/usr/local/bin/moon-bridge`
2. 创建 systemd service `moon-bridge.service`（端口 8790）
3. 更新 `~/.codex/config.toml`：`base_url = "http://127.0.0.1:8790/v1"`
4. 停用 volc_proxy：`systemctl stop volc_proxy && systemctl disable volc_proxy`
5. cc-connect 无需改动（它只做 Codex CLI 会话桥接）

## Codex CLI v0.139 特殊要求

### wire_api 必须 = "responses"

v0.139 移除了 `wire_api = "chat"` 支持，必须用 `wire_api = "responses"`：

```toml
# ❌ v0.139 报错
wire_api = "chat"

# ✅ 正确
wire_api = "responses"
```

Moon Bridge 原生支持 `/v1/responses` 端点（已实测验证）。

### api_key 必须写死，不能用 env_key 占位

通过本地代理（moon-bridge）连接时，Codex 仍要求提供 API key。不能用 `env_key` 指向不存在或空的环境变量：

```toml
# ❌ env_key 被当环境变量名查，不存在就报 Missing environment variable
env_key = "NONE"

# ✅ 直接写 dummy 值，Moon Bridge 不验证
api_key = "noop"
```

