# Codex Desktop Windows：Plus OAuth + ofo 双 Provider 配置

## 适用场景

Windows 本地 Codex Desktop v26.527+，已有 ofo 中转站（API key 模式），新增 OpenAI Plus 订阅（OAuth 模式），需要双 provider 共存，一键切换。

## 配置结构

`%USERPROFILE%\.codex\config.toml`：

```toml
model_provider = "openai"          # 主力：Plus OAuth
model = "gpt-5.4"
model_reasoning_effort = "medium"
network_access = "enabled"
disable_response_storage = true

[model_providers.ofoxai]           # 备选：ofo API key
name = "OfoxAI"
base_url = "https://api.ofox.io/v1"
env_key = "OFOXAI_API_KEY"         # ⚠️ 必须独立变量名，不能用 OPENAI_API_KEY

[model_providers.deepseek]         # ccx 代理（可选）
name = "DeepSeek"
base_url = "http://127.0.0.1:3000/v1"

[model_providers.glm]              # ccx 代理（可选）
name = "zai"
base_url = "http://127.0.0.1:3000/v1"

[model_providers.kimi]             # ccx 代理（可选）
name = "kimi"
base_url = "http://127.0.0.1:3000/v1"
```

**注意**：
- `openai` provider 不需要显式定义 `[model_providers.openai]` 块。OAuth 登录后 Codex Desktop 自动内置。
- **⚠️ ofoxai 必须用独立的 `env_key`**（如 `OFOXAI_API_KEY`），不能用 `OPENAI_API_KEY`。原因见下方「Pitfall: OAuth 清空了 OPENAI_API_KEY」。

## 切换方式

改 `model_provider` 一行，重启 Codex Desktop：

```toml
model_provider = "ofoxai"   # 切到 ofo
# model_provider = "openai" # 切回 Plus
```

切换就是一行配置，5 秒完成。不影响历史 session。

## Plus OAuth 登录流程

1. Codex Desktop → File → Log Out（如已登录其他 provider）
2. 清空旧 token：删除 `%USERPROFILE%\.codex\` 下的 `auth.json`、`credentials.json`、`token.json`
3. 重新打开 → 点击「Sign in with OpenAI」
4. 浏览器弹窗 → 用 Plus 账号授权
5. 手机验证 — **⚠️ OpenAI 不支持 +86 中国手机号**，见下方「手机验证」

### 手机验证：+86 不支持

OpenAI 要求手机验证，但 **中国手机号 (+86) 无法接收验证码**。2026-06-03 老唐实测验证方案：

| 方案 | 操作 | 成本 | 结果 |
|------|------|------|------|
| **bewild.ai 美区号 + WhatsApp** ✅ | [bewild.ai/overseas-phone/16089292935](https://bewild.ai/overseas-phone/16089292935) 付费获取美区号 **16089292935** → 验证界面选 **WhatsApp** → 填美区号 → 验证码发到 WhatsApp | **$8/月** | ✅ 老唐实测通过 |
| **WhatsApp + +86** | 验证界面选 WhatsApp 渠道，填 +86 手机号。有时比短信宽松 | 免费 | ⚠️ 不稳定 |
| **接码平台一次性** | sms-activate.org 注册 → 充值 $1 → 搜 OpenAI → 获取虚拟号 | ~¥5 | ⚠️ 一次性，不可复用 |

**推荐且唯一可靠方案**：bewild.ai 持续可用美区号 + WhatsApp（$8/月）。号码一旦绑定 OpenAI 账号，后续登录不再验证。该号码也可用于 OpenAI 账号注册。

## 常见问题

### ⚠️ Pitfall: OAuth 登录清空了 OPENAI_API_KEY

**现象**：Plus OAuth 登录后切回 ofoxai，报认证失败，但 key 明明正确。

**根因**：OAuth 登录后 `auth.json` 自动变为：

```json
"auth_mode": "chatgpt",
"OPENAI_API_KEY": null
```

ofoxai provider 从 `OPENAI_API_KEY` 读 key → 读到 null → 认证失败。

**修复**：ofoxai 用**独立的 `env_key`**，不依赖被 OAuth 清空的 `OPENAI_API_KEY`：

```toml
[model_providers.ofoxai]
name = "OfoxAI"
base_url = "https://api.ofox.io/v1"
env_key = "OFOXAI_API_KEY"    # 独立变量，不被 OAuth 影响
```

然后在 Windows 环境变量中设置 `OFOXAI_API_KEY`：

```powershell
[Environment]::SetEnvironmentVariable("OFOXAI_API_KEY", "sk-of-你的ofo-key", "User")
```

**原则**：OAuth 模式 + 第三方 provider 共存时，每个第三方 provider 必须用独立 `env_key`，不能共享 `OPENAI_API_KEY`。

### refresh_token 空字符串报错

```
Failed to refresh token: 400 Bad Request: Invalid 'refresh_token': empty string
```

**原因**：ofo API key 模式不产生 refresh_token，切 Plus OAuth 时旧 token 残留。

**修复**：删除 `%USERPROFILE%\.codex\` 下的 `auth.json`、`credentials.json`、`token.json`，重新登录。

### Plus 不需要 API key

Plus 走 OAuth，不需要 `env_key` 或手动配 API key。不要去找 API key 生成入口——Plus 没有这个。

### 历史 session 不丢失

切换 provider 不影响本地存储的对话记录（`%USERPROFILE%\.codex\sessions\`）。所有历史 session、项目交付物依然可见。

## 老唐实测配置（2026-06-03 通过）

完整 `%USERPROFILE%\.codex\config.toml`：

```toml
model_provider = "openai"          # 主力：Plus OAuth（改这里切换）
model = "gpt-5.4"
model_reasoning_effort = "medium"
network_access = "enabled"
disable_response_storage = true

[model_providers.ofoxai]           # 兜底：ofo 中转站
name = "OfoxAI"
base_url = "https://api.ofox.io/v1"
env_key = "OFOXAI_API_KEY"         # ← 独立变量，不被 OAuth 清空

[model_providers.deepseek]         # ccx 代理 → DeepSeek
name = "DeepSeek"
base_url = "http://127.0.0.1:3000/v1"

[model_providers.glm]              # ccx 代理 → GLM
name = "zai"
base_url = "http://127.0.0.1:3000/v1"

[model_providers.kimi]             # ccx 代理 → Kimi
name = "kimi"
base_url = "http://127.0.0.1:3000/v1"
```

环境变量（Windows 系统环境变量）：
- `OFOXAI_API_KEY` = `sk-of-xxx`（ofo key，从原来的 `OPENAI_API_KEY` 复制）
- `OPENAI_API_KEY` 已被 OAuth 置 null，不再使用

## 运维速查卡

| 操作 | 命令 / 位置 |
|------|------------|
| 切 Plus | `model_provider = "openai"` → 重启 |
| 切 ofo | `model_provider = "ofoxai"` → 重启 |
| ofo key 环境变量 | `OFOXAI_API_KEY`（Windows 系统变量） |
| OAuth 报 refresh_token 空 | 删 `%USERPROFILE%\.codex\auth.json` + `credentials.json` + `token.json` |
| 接码平台 | bewild.ai 美区号 16089292935，WhatsApp 收码，$8/月 |
| 南星服务端 | deepseek 为主，不走 Plus，维持现状 |

## 设计原则

- **Plus 主力，ofo 兜底**：Plus 限流时秒切 ofo，不中断工作
- **ofo 不限量，不可丢弃**：是最后一道防线
- **南星服务器维持 deepseek**：Plus 不需要部署到服务端
