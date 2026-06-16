# 微光服务器部署 Codex CLI + GPT Plus 订阅

> ⚠️ **已弃用**（2026-06-11）。GPT Plus 路径因 API 余额不足放弃，最终走 **DeepSeek**。当前方案见 `references/remote-codex-moon-bridge-deploy.md`。
>
> 2026-06-10 初始部署完成，待老唐用 key 登录验证。

## 背景

- 老唐有 ChatGPT Plus 订阅（GPT-5.4），本地使用受外网不稳定影响
- 南星（国内）主用 DeepSeek V4，不适合切 GPT
- 微光在新加坡，OpenAI API 直连无阻
- 老唐通过 VS Code SSH 到微光服务器使用 Codex CLI

## 架构

```
老唐 VS Code → SSH → 微光(新加坡) → codex CLI → OpenAI API(直连)
```

无需代理、无需 moon-bridge、无需 cc-connect（除非要飞书集成）。

## 认证隔离（防封号）

```
本地：Codex Desktop → OAuth 登录 → 美区 IP（TZ）
微光：Codex CLI    → API key    → 新加坡 IP
                   ↑ 互不干扰 ↑
```

- API key 和网页 OAuth 是两套独立认证体系
- 新加坡是 OpenAI 正式支持地区，API 调用不受地域限制
- **红线**：同一 OAuth token 从两个地区同时登录网页会触发异地告警
- **安全做法**：微光只用 `--with-api-key`，不用 `--with-access-token`（OAuth token）

## 已完成的部署（2026-06-10）

```bash
# 微光上已执行
apt install -y npm                              # npm 9.2.0
npm install -g @openai/codex@0.139.0            # Codex CLI v0.139.0
mkdir -p ~/.codex
scp agentuser@1.12.253.209:/home/agentuser/configs/micro-codex-config.toml ~/.codex/config.toml
```

## 待老唐执行（最后一步）

```bash
# 微光 VS Code SSH 终端
echo "sk-你的key" | codex login --with-api-key
codex "回复一个字：好"
# 期望：好
```

## 当前 config.toml 内容

```toml
model_provider = "openai"
model = "gpt-5.4"
model_reasoning_effort = "medium"
network_access = "enabled"
disable_response_storage = true

[model_providers.openai]
name = "OpenAI"
base_url = "https://api.openai.com/v1"
env_key = "OPENAI_API_KEY"
wire_api = "responses"
requires_openai_auth = true

[models_metadata]
"gpt-5.4" = { context_window = 200000, max_output_tokens = 32768 }
"gpt-5.4-mini" = { context_window = 200000, max_output_tokens = 32768 }
"o4-mini" = { context_window = 200000, max_output_tokens = 100000 }
```

## 南星侧 config 模板位置

`/home/agentuser/configs/micro-codex-config.toml`

## 注意事项

- 微光已运行 Hermes v0.14.0（手动进程），Codex CLI 按需启动不常驻，无资源冲突
- 不需要飞书集成时无需 cc-connect
- Key 泄露后换 key：重新生成 → `echo "new-key" | codex login --with-api-key`
