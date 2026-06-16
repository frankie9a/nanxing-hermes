---
name: claude-code-thirdparty-config
title: 本地 Agent 第三方 Provider 配置合集（Claude Code + Codex Desktop + Codex CLI）
description: 本地 Claude Code（settings.json）+ Codex Desktop Windows（config.toml）+ 服务器 Codex CLI（config.toml）通过中转站或官方订阅接入模型的完整配置流程。三者是独立产品，配置文件格式和路径不同
tags: [claude-code, codex-desktop, codex-cli, weelinking, api-proxy, windows, settings, oauth, ofo, failover, model-switching, queue-daemon]
related_skills: [cc-worker, codex-dispatch, codex]
created: 2026-05-01
version: 1.4.0
last_updated: 2026-06-04
---

# 本地 Agent 第三方 Provider 配置合集

> **注意**：本 skill 覆盖三个独立产品，配置文件格式和路径互不相同：
> - **Claude Code**（Anthropic 出品）→ `%USERPROFILE%\.claude\settings.json`
> - **Codex Desktop**（OpenAI 出品，Windows 桌面版）→ `%USERPROFILE%\.codex\config.toml`
> - **Codex CLI**（OpenAI 出品，Linux 服务器版）→ `~/.codex/config.toml`

---

# Part 1：Claude Code（Anthropic 出品）

> 配置文件：`%USERPROFILE%\.claude\settings.json`

## 适用场景

Windows 11 本地 Claude Code v2.1.116~v2.1.120（含模型校验 Bug 的版本），需要通过国内中转站（如 weelinking）使用 Claude 模型，但遇到以下报错：

```
There's an issue with the selected model (claude-sonnet-4-6). It may not exist or you may not have access to it. Run /model to pick a different model.
```

即使 `curl` 直调中转站 API 正常返回，Claude Code 仍报此错。

**根因**：Claude Code v2.1.120 的模型校验 Bug（GitHub Issue #26408），对自定义 Base URL + 非官方模型名的组合，校验逻辑过于严格。

## 核心配置（解决模型校验）

### settings.json 配置

文件路径：`C:\Users\<用户名>\.claude\settings.json`

```json
{
  "model": "sonnet",
  "permissions": {
    "defaultMode": "acceptEdits"
  },
  "env": {
    "ANTHROPIC_AUTH_TOKEN": "sk-your-api-key",
    "ANTHROPIC_BASE_URL": "https://api.weelinking.com",
    "ANTHROPIC_MODEL": "claude-sonnet-4-6",
    "ANTHROPIC_DEFAULT_OPUS_MODEL": "claude-sonnet-4-6",
    "ANTHROPIC_DEFAULT_SONNET_MODEL": "claude-sonnet-4-6",
    "ANTHROPIC_DEFAULT_HAIKU_MODEL": "claude-haiku-4-5-20251001",
    "CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS": "1",
    "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1",
    "CLAUDE_CODE_DISABLE_NONSTREAMING_FALLBACK": "1",
    "CLAUDE_CODE_EFFORT_LEVEL": "max"
  }
}
```

### 关键参数说明

| 参数 | 值 | 说明 |
|------|-----|------|
| `ANTHROPIC_BASE_URL` | `https://api.weelinking.com` | **必须去掉 `/v1` 后缀**。Claude Code 会自动追加 `/v1/messages`，写了 `/v1` 会变成 `/v1/v1/...` 导致失败 |
| `ANTHROPIC_AUTH_TOKEN` | 中转站 Key | 写在 settings.json 内联，不设系统环境变量 |
| `ANTHROPIC_MODEL` | `claude-sonnet-4-6` | **必须显式指定**。帮助 Claude Code 绕过模型校验时的模糊匹配 |
| `CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS` | `1` | 禁用实验性 Beta 请求头，避免中转站不识别报错 |

### 验证

```bash
claude
# 启动页显示：Sonnet 4.6 · API Usage Billing
# 输入对话，首字时间应在 3~5s（取决于中转站响应）
```

## DeepSeek V4 回退方案

当 weelinking 不可用或预算受限时，切换回 DeepSeek V4：

```bash
# 备份当前 settings.json（如果还没备份）
copy C:\Users\23684\.claude\settings.json C:\Users\23684\.claude\settings.wl.bak
copy C:\Users\23684\.claude\settings.dsv4.json C:\Users\23684\.claude\settings.json
```

DeepSeek V4 配置示例：

```json
{
  "$schema": "https://json.schemastore.org/claude-code-settings.json",
  "env": {
    "ANTHROPIC_AUTH_TOKEN": "sk-deepseek-key",
    "ANTHROPIC_BASE_URL": "https://api.deepseek.com/anthropic",
    "ANTHROPIC_DEFAULT_OPUS_MODEL": "deepseek-v4-pro",
    "ANTHROPIC_DEFAULT_SONNET_MODEL": "deepseek-v4-pro",
    "ANTHROPIC_DEFAULT_HAIKU_MODEL": "deepseek-v4-flash",
    "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1",
    "CLAUDE_CODE_DISABLE_NONSTREAMING_FALLBACK": "1",
    "CLAUDE_CODE_EFFORT_LEVEL": "max"
  },
  "model": "haiku",
  "permissions": {
    "defaultMode": "acceptEdits"
  }
}
```

## MiniMax M3 配置（Anthropic 兼容 API）

MiniMax 官方 `https://api.minimaxi.com/anthropic` 端点完全兼容 Anthropic Messages API，Claude Code 可直接接入，无需 LiteLLM 等代理层。

**模型名：`MiniMax-M3`**（2026-06-12 微光 settings.json 验证通过）。curl 直连返回正常。

### settings.json 配置（推荐，优先级高于 .bashrc）

```json
{
  "env": {
    "ANTHROPIC_BASE_URL": "https://api.minimaxi.com/anthropic",
    "ANTHROPIC_AUTH_TOKEN": "sk-cp-...",
    "ANTHROPIC_MODEL": "MiniMax-M3",
    "ANTHROPIC_DEFAULT_OPUS_MODEL": "MiniMax-M3",
    "ANTHROPIC_DEFAULT_SONNET_MODEL": "MiniMax-M3",
    "ANTHROPIC_DEFAULT_HAIKU_MODEL": "MiniMax-M3",
    "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1",
    "CLAUDE_CODE_DISABLE_NONSTREAMING_FALLBACK": "1",
    "CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS": "1",
    "CLAUDE_CODE_EFFORT_LEVEL": "high",
    "DISABLE_AUTOUPDATER": "1"
  },
  "permissions": {
    "allow": ["Read", "Write", "Edit", "Glob", "Grep", "Bash(python3 *)", "Bash(node *)", "Bash(ls *)", "Bash(cat *)", "Bash(mv *)", "Bash(mkdir *)", "Bash(chmod *)", "Bash(pip *)", "Bash(curl *)"],
    "defaultMode": "auto"
  }
}
```

### ⚠️ 诊断：402 insufficient balance 的两种根因

| 根因 | 症状 | 诊断 | 修复 |
|------|------|------|------|
| `.bashrc` 环境变量污染（多个旧 key 残留） | `settings.json` 正确但 CC 仍报 402 | `grep ANTHROPIC_AUTH_TOKEN ~/.bashrc` 看到多条 | `sed -i '/^export ANTHROPIC\|^export CLAUDE_CODE/d' ~/.bashrc` |
| **`settings.local.json` 覆盖 `settings.json`** | 改了 `settings.json` 的 `disableBuiltinTools` / `permissions` 不生效 | `cat ~/.claude/settings.local.json` 存在且包含冲突键 | 修改或删除 `settings.local.json` 中的冲突项 |
| Token Plan key 余额真的不足 | curl 直连也报 402 | 同上 | 充值或换 key |

> **settings.json > .bashrc**：CC 优先读 settings.json，但 .bashrc 中的 `export ANTHROPIC_*` 会污染子进程环境。诊断时先 `grep -n 'ANTHROPIC' ~/.bashrc` 排查污染。

完整配置指南见 `references/minimax-m3-anthropic-api.md`。

## Key 管理原则

- **Key 统一放在 settings.json 的 `env` 块中**，不要写入系统环境变量
- 原因：系统环境变量中的 Key 会与 CC Switch 工具冲突（触发告警），且双端存在优先级问题
- 两套方案切换只需替换 settings.json 一个文件，与环境变量完全脱钩

## 模型切换说明

- Claude Code `/model` 命令切换模型后，退出时自动将最后一次选择写回 settings.json 的 `model` 字段
- 这不影响 `env` 块中的配置
- 如果想固定默认模型，手动编辑 `model` 字段即可

## 已知无效的方案

### `CLAUDE_CODE_DISABLE_MODEL_VALIDATION=1`

**此环境变量不存在于 Claude Code 官方环境变量文档中。** 这是豆包等 AI 工具建议的"解法"，但经官方文档核实（code.claude.com/docs/zh-CN/env-vars），所有 `CLAUDE_CODE_DISABLE_*` 变量共 23 个，没有 MODEL_VALIDATION。不要使用。

### 降级到 v2.1.115/v2.0.0

技术上可行（v2.0.0 没有模型校验逻辑），但需要 npm 降级操作，且每次启动提示升级。不是推荐方案。

---

# Part 2：Codex Desktop Windows（OpenAI 出品）

> 配置文件：`%USERPROFILE%\.codex\config.toml`（TOML 格式，非 JSON）

## Codex Desktop Windows：Plus OAuth + ofo 双 Provider

完整双 provider 指南见 `references/codex-desktop-windows-plus.md`。

核心要点：
- Plus OAuth 登录 → `model_provider = "openai"`（主力）
- ofo API key → `model_provider = "ofoxai"`（兜底），必须用独立 `env_key="OFOXAI_API_KEY"`
- ⚠️ OAuth 登录会把 `auth.json` 的 `OPENAI_API_KEY` 置为 null，第三方 provider 必须用独立变量
- 切换就是改一行 `model_provider`，重启即可
- Plus 不需要 API key
- refresh_token 空字符串报错 → 删 `auth.json`/`credentials.json`/`token.json`
- +86 手机验证绕过 → 见 reference 文件含 bewild.ai 实测方案

## Codex Desktop Windows：GPT Plus 使用最佳实践

完整 Token 节省 + 业务价值提升指南见 `references/codex-desktop-plus-best-practices.md`。

核心要点：
- **四段式提示词**（Goal/Context/Constraints/Done when）：避免 Codex "猜"意图，从 5~8 轮压缩到 1~2 轮
- **推理强度分档**：日常用 medium（省 ~40% token），复杂任务才提档
- **AGENTS.md 精简**：月省 7.5~30 万 token
- **Appshots + 浏览器标注**：前端样式调整从 4 轮 → 1 轮
- **Goal 模式**：长任务自动化，减少 80% 重复性开发
- **Plan 模式**：杜绝 90% 方向性错误
- **代码审查自动化**：PR 审查从 4 小时 → 15 分钟
- **ofo 双 Provider 兜底**：Plus 额度用完自动切换

## Codex Desktop Windows：协同规则指令模板

可直接用于 `%USERPROFILE%\.codex\AGENTS.md` 的模板：
- **模板文件**：`templates/codex-desktop-instructions-v3.md`
- **适用**：Codex Desktop v26.601 + GPT Plus OAuth（GPT-5.4/5.5）
- **核心特性**：
  - 启动检查上下文
  - 来源标注（已验证/来自记忆/推断）
  - **三轮交付制**（需求→方案→终稿，禁止渐进式交付）
  - **风格保留条款**（不压制 GPT-5.5 推理能力，只约束交互行为）
  - 四类沉淀规则、反漂移机制、收尾检查清单
- **与旧版差异**：v2.0 偏执行引擎 → v3.0 升级为长期执行型合作者 → v3.1 增加 GPT-5.5 风格保护

### ⚠️ 关键区分：Desktop 用 AGENTS.md，CLI 用 instructions.md

| 产品 | 提示词文件 | 机制 | 层级叠加 |
|------|-----------|------|---------|
| **Codex Desktop**（Windows GUI） | `%USERPROFILE%\.codex\AGENTS.md` | 官方原生 | ✅ 全局+项目级 |
| **Codex CLI**（Linux 服务器） | `~/.codex/instructions.md` | 自定义扩展 | ❌ 单文件 |

Desktop 的 `AGENTS.md` 支持**层级叠加**：
- **全局层**：`~/.codex/AGENTS.md`（所有项目通用）
- **项目层**：项目根目录 `AGENTS.md`（覆盖/叠加全局规则）
- 查找顺序：`AGENTS.override.md` → `AGENTS.md` → 备用文件名
- 默认大小限制：32 KiB（`project_doc_max_bytes`）

**验证加载**：启动 Codex 后输入 `List the instruction sources you loaded.`，应看到 `~/.codex/AGENTS.md`。

### v3.1 新增：GPT-5.5 风格保护条款

老唐反馈：GPT-5.4/5.5 的渐进式交付问题（"如果你愿意我可以继续"）需要约束，但**不能压制模型核心能力**。

**约束层**（交互行为，硬规则）：
- 3 轮内出终稿（需求→方案→交付）
- 禁止渐进式询问、自我审查后反问确认
- 输出极简：结论+可执行产物，不给过程描述

**风格层**（思维能力，保留不压制）：
- 链式思考、假设检验、边界分析等核心能力不得削弱
- 技术选型、架构建议保留专业判断权
- 多方案场景：推荐方案+备选简述，不展开每个方案的完整分析

**记忆层**（自动加载，越用越懂）：
- `preferences.md`：决策风格、输出格式、交互禁忌、活跃工作项
- `pitfalls.md`：已验证的踩坑记录
- 每次会话自动读取，用户纠正立即更新

## Codex Desktop Windows：社区 Skills 评估方法论

当遇到社区推荐的 Codex skill 时：
- **评估参考**：`references/codex-skills-assessment.md`
- **覆盖**：五步评估框架（识别实质 → 判断 Desktop vs CLI → 与现有架构对比 → 安装验证 → 验收）+ 三个实战案例

---

# Part 3：Codex CLI（OpenAI 出品，Linux 服务器）

> 配置文件：`~/.codex/config.toml`（TOML 格式）

## Codex CLI 第三方 Provider 配置（Linux/服务器）

### 适用场景

服务器端部署 Codex CLI，通过第三方聚合平台（如 ofox.ai）调用 OpenAI 模型。

### 配置文件

路径：`~/.codex/config.toml`

```toml
model_provider = "ofoxai"
model = "gpt-5.4"
model_reasoning_effort = "medium"
network_access = "enabled"
disable_response_storage = true

[model_providers.ofoxai]
name = "OfoxAI"
base_url = "https://api.ofox.io/v1"
env_key = "OPENAI_API_KEY"
wire_api = "responses"
requires_openai_auth = true
```

### 环境变量

路径：`~/.codex/.env`

```bash
OPENAI_API_KEY=sk-your-ofoxai-key
```

### 验证步骤

```bash
# 1. 验证 API 连通性
curl -s https://api.ofox.io/v1/models -H "Authorization: Bearer $OPENAI_API_KEY"

# 2. 验证 chat completions
curl -s https://api.ofox.io/v1/chat/completions \
  -H "Authorization: Bearer $OPENAI_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model": "openai/gpt-5.4-mini", "messages": [{"role": "user", "content": "Hello"}]}'

# 3. 验证 Codex CLI 直接调用
codex exec --skip-git-repo-check "写一个 Python 函数"
```

### ⚠️ 核心架构约束：Codex CLI 强制 responses API

**Codex CLI 0.135.0 强制使用 `wire_api = "responses"`（OpenAI Responses API，端点 `/v1/responses`），不接受 chat completions 格式。** 这是 Codex CLI 与第三方 provider 集成的最大障碍。

| Provider | 支持 `/v1/responses`？ | 结论 |
|----------|----------------------|------|
| ofox.io (GPT 模型) | ✅ 正常 | **可直连 Codex CLI**，零代理 |
| ofox.io (DeepSeek 模型) | ❌ 404 | 不可直连，需 responses→chat 代理 |
| 火山引擎 | ✅ `/api/v3/responses` | 可直连，但有字段兼容问题（需轻量过滤代理） |
| Kimi Code Plan | ❌ 专用格式 | 需代理适配 |
| OpenAI 官方 | ✅ 原生 | 无需代理 |

**结论**：ofox.io GPT 模型是可直连 Codex CLI 的唯一低成本第三方渠道。DeepSeek 无论走火山引擎还是 ofox.io 都需要代理，区别仅在于代理复杂度。

### 常见 Provider 配置

| Provider | base_url | 模型示例 | 格式 | 代理需求 | image input |
|----------|----------|---------|------|---------|-------------|
| ofoxai | `https://api.ofox.io/v1` | `openai/gpt-5.4-mini`, `deepseek/deepseek-v4-pro` | OpenAI chat | ⚠️ 需 responses→chat 代理 | GPT ✅ / DeepSeek ❌ |
| ofoxai (国际) | `https://api.ofox.ai/v1` | `openai/gpt-5.4-mini` | OpenAI chat | ⚠️ 需代理 | ✅ |
| 火山引擎 Volc | `https://ark.cn-beijing.volces.com/api/v3` | `deepseek-v4-pro-260425` | responses | ⚠️ 需字段过滤代理 | ❌ 不支持 |
| Kimi Code Plan | `https://api.kimi.com/coding/` | `kimi-for-coding` | 专用 | ⚠️ 需代理 | — |
| MiniMax-CN | `https://api.minimaxi.com/anthropic` | `MiniMax-M2.7` / `MiniMax-M3` | Anthropic | ✅ Claude Code 可直连（见 references/minimax-m3-anthropic-api.md）；❌ Codex CLI 不兼容 | — |

### ofox.io 模型可用性（2026-06-01 实测）

ofox.io 支持 **97 个模型**。**关键差异**：GPT 系列支持 `/v1/responses`，DeepSeek 系列不支持。

| 模型 ID | 类型 | /v1/responses | 可直连 Codex CLI？ |
|---------|------|--------------|-------------------|
| `openai/gpt-5.4-mini` | GPT-5.4-mini | ✅ 正常 | ✅ 直连可用 |
| `openai/gpt-5.4` | GPT-5.4 | ✅ 正常 | ✅ 直连可用 |
| `deepseek/deepseek-v4-pro` | DeepSeek V4 Pro | ❌ 404 | ❌ 需代理 |
| `deepseek/deepseek-v4-flash` | DeepSeek V4 Flash | ❌ 404 | ❌ 需代理 |
| `deepseek/deepseek-v3.2` | DeepSeek V3.2 | ❌ 404 | ❌ 需代理 |

**结论**：ofox.io 的 GPT 模型可直接用于 Codex CLI（`wire_api = "responses"`），**零代理**。DeepSeek 模型需要 responses→chat 代理。这是选择 ofox.io GPT 作为 Codex 备选渠道的关键原因。

### ofox.io 定价参考（美元/每 token）

| 模型 | 输入 | 输出 | 缓存命中 |
|------|------|------|---------|
| `deepseek/deepseek-v4-pro` | $0.00000174 | $0.00000348 | $0.000000145 |
| `deepseek/deepseek-v4-flash` | $0.00000014 | $0.00000028 | $0.000000028 |
| `openai/gpt-5.4-mini` | $0.00000075 | $0.0000045 | $0.000000075 |
| `openai/gpt-5.4` | $0.0000025 | $0.000015 | $0.00000025 |

### 关键坑点

1. **Codex CLI responses API 硬约束**：0.135.0 强制 `/v1/responses`，只有支持该端点的 provider 才能直连
2. **ofox.io 分模型对待**：GPT 模型支持 `/v1/responses`（可直连 Codex CLI），DeepSeek 模型不支持（需代理）
3. **火山引擎字段兼容**：`/api/v3/responses` 可用但需轻量过滤代理（`volc_proxy.py`）
4. **Kimi Code Plan 限制**：仅允许 Kimi CLI、Claude Code 等官方 Coding Agent 调用，直接 curl 会 403
5. **MiniMax 格式不兼容**：只支持 Anthropic 格式（`/v1/messages`），Codex CLI 需要 OpenAI 格式
6. **国内节点优先**：ofox.ai 国际节点可能不稳定，国内 `api.ofox.io` 更可靠

## cc-connect Token 节省配置

cc-connect daemon 飞书消息转发有三项配置可大幅节省 token：

| 配置 | 作用 | 预期节省 |
|------|------|----------|
| `tool_messages = false` | 关闭工具调用进度卡片 | 复杂任务 ~73% |
| `thinking_messages = false` | 关闭思考过程消息 | 减少冗余输出 |
| `progress_style = "compact"` | 进度合并为单条流式消息 | 代替多张卡片刷屏 |

配置位置：`~/.cc-connect/config.toml` → `[projects.platforms.options]` 块。

```toml
[projects.platforms.options]
app_id = "cli_xxx"
app_secret = "xxx"
enable_feishu_card = false
tool_messages = false        # 关闭工具进度消息
thinking_messages = false    # 关闭思考过程消息
progress_style = "compact"   # 进度合并为单条流式消息
```

生效方式：**手动** `cc-connect daemon restart`（agent 不改进程）。

验证：发一条带工具调用的消息，看飞书是否只显示单条流式消息而非多张卡片。

### 双 Provider 架构

Codex CLI 通过 cc-connect daemon（飞书桥接）运行时，provider 配置涉及 **两个文件**：

| 文件 | 作用 | 字段 |
|------|------|------|
| `~/.codex/config.toml` | Codex CLI 模型配置 | `model_provider`, `model`, `[model_providers.*]` |
| `~/.config/systemd/user/cc-connect.service.d/env.conf` | cc-connect 环境变量注入 | `ARK_API_KEY`, `OPENAI_API_KEY` |

**⚠️ 切换 Provider 时必须同步修改两个文件，否则 key 不匹配。**

### ⚠️ Pitfall #1：cc-connect env.conf 中 key 被覆盖

从 ofoxai 切换到 volc（火山引擎）时，容易错误地将 `OPENAI_API_KEY` 设为 `ARK_API_KEY` 的值，导致切回 ofoxai 时 401 认证失败。

**错误状态示例**：
```
# cc-connect env.conf — 两个 key 相同，ofox.io 不可用！
Environment="ARK_API_KEY=ark-9efc..."
Environment="OPENAI_API_KEY=ark-9efc..."   ← 应该是 sk-of-...
```

**正确状态**：
```
Environment="ARK_API_KEY=ark-9efc..."       # 火山引擎 key
Environment="OPENAI_API_KEY=sk-of-..."       # ofox.io key
```

**恢复方法**：ofox.io key 通常在 `~/.bashrc` 中（`export OPENAI_API_KEY=sk-of-...`）。切换时用它覆盖 env.conf。

### ⚠️ Pitfall #3：Codex CLI 模型分层策略（flash vs pro）🚫 已撤回

日常飞书对话大部分是简单任务，理论上 flash 可省 token。**但实际不可行**：
- Codex 在飞书沙箱中无法自行执行 `switch-profile.sh` + `systemctl restart`
- 让老唐在两个 agent 之间切来切去，体验极差
- 火山引擎 DeepSeek 本身极便宜，省的钱一个月不到 5 元，不值

**结论**：保持单一 pro 模型，通过 skills 精简（28→13）+ cc-connect 三项配置（token 节省 ~73%）来省钱，不动模型。

### ⚠️ Pitfall #4：volc_proxy 健壮性（systemd 化管理）

代理最初是 `bash -lic` 启动的裸进程，三方面脆弱：
1. 崩溃不重启（Codex 飞书全挂）
2. 单线程阻塞（高峰期排队超时）
3. Debug 日志膨胀（`/tmp/volc_debug.log` 一天可达 180MB）

**修复方案**：代理已升级为 systemd user service，模板见 `templates/volc-proxy.service`。核心特性：
- `Restart=always` — 崩溃自动重启
- `ThreadingMixIn` — 多线程并发
- `VOLC_PROXY_DEBUG=0` — 关闭冗余日志

部署命令：
```bash
cp ~/.hermes/skills/claude-code-thirdparty-config/templates/volc-proxy.service ~/.config/systemd/user/volc-proxy.service
systemctl --user daemon-reload
systemctl --user enable --now volc-proxy.service
rm -f /tmp/volc_debug.log ~/.codex/volc_proxy_new.log
```

Profile 切换脚本：`scripts/switch-profile.sh`（⚠️ 已撤回 flash 分层，保留脚本仅作为模型切换工具，日常不用）。

验证：`systemctl --user status volc-proxy` 应显示 `active (running)`。详细缺陷记录见 `references/volc-proxy-bugs.md`。

### ⚠️ Pitfall #5：volc_proxy.py status 补丁（两轮演变终版）

火山引擎代理（`~/.codex/volc_proxy.py`）必须为所有 list 型 input items 无条件补 `"status": "completed"`。此规则经历两轮演变：

- **Round 1**（5/30）：无条件补 → 简单请求 400 → 改为条件补（仅 `previous_response_id` 时）
- **Round 2**（6/1 晚）：条件补 → 新会话也 400（火山引擎升级了 API） → 改回无条件补

**终版代码**：
```python
# ✅ 无条件补 status（火山引擎 /v3/responses 对所有 list input 都要求此字段）
if isinstance(data.get('input'), list):
    for item in data['input']:
        if isinstance(item, dict) and 'status' not in item:
            item['status'] = 'completed'
```

**教训**：火山引擎 `/v3/responses` API 行为不稳定，无条件补是最安全策略。详细记录见 `references/volc-proxy-bugs.md`。

### Key 找回方法

当 ofox.io 返回 401 但 key 确定存在时，可能是 cc-connect env.conf 被错误覆盖。检查顺序：

```bash
# 1. 查 bashrc 中的原始 key（Hermes 日志会脱敏，用 xxd 直接读取）
sed -n '124p' ~/.bashrc | xxd | head -6   # 找到 OPENAI_API_KEY 行

# 2. 查 cc-connect 实际环境（对比是否正确）
sudo cat /proc/$(pgrep -f cc-connect | head -1)/environ | tr '\0' '\n' | grep OPENAI

# 3. 如果不一致，修复 env.conf 然后重启
systemctl --user restart cc-connect
```

### ⚠️ Pitfall #6：deepseek-v4-pro 不支持 image input（火山引擎）

Codex CLI 调用 `view_image` 等 tool 时，会将图片以 `image_url`（base64 data URI）形式传入请求。火山引擎的 deepseek-v4-pro 模型不支持多模态输入，返回：

```json
{"error":{"code":"InvalidParameter","message":"Model do not support image input."}}
```

**影响范围**：
- 火山引擎 `deepseek-v4-pro-260425` / `deepseek-v4-flash-260425` — ❌ 不支持 image input
- ofox.io GPT 模型（`openai/gpt-5.4`, `openai/gpt-5.4-mini`）— ✅ 支持 vision

**排查路径**：
1. 确认报错来源：火山引擎 API 返回（非 Codex CLI 本地错误）
2. 检查 session 日志：`~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl` 中搜索 `input_image`
3. 确认触发操作：Codex 调用了 `view_image` / `screenshot` / 其他 image tool

**修复方案**：
- 方案 A（推荐）：切换至支持 vision 的模型（如 ofox.io 的 GPT 系列）
- 方案 B：避免在 Codex 会话中使用 image 相关 tool

**参考**：`references/codex-image-input-compatibility.md`

### ⚠️ Pitfall #7：Codex CLI 配置变更后必须重启生效

Codex CLI 的 `config.toml` 在进程启动时一次性加载，运行中修改不热生效。这与 Hermes Gateway 不同（Hermes config.yaml 部分配置支持热加载）。

**症状**：修改 `~/.codex/config.toml` 后（如切换 model、改 fallback 链），新配置未生效。
**根因**：Codex CLI 进程（`codex gateway run` 或 TUI 模式）在启动时读取 config，之后只读缓存。
**修复**：
```bash
# 找到 Codex 进程并重启
pkill -f "codex.*gateway"  # 或找到具体 PID
# 然后重新启动 Codex CLI（根据启动方式）
codex  # TUI 模式会自动重新加载
```
**注意**：Codex CLI 没有 systemd service（南星直接跑 `hermes_cli.main gateway run --replace`），重启就是杀旧进程起新的。

### Provider 验证步骤
```bash
# 1. 直连验证（绕过代理）
curl -s -X POST "https://ark.cn-beijing.volces.com/api/v3/responses" \
  -H "Authorization: Bearer $ARK_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-v4-pro-260425","input":[{"role":"user","content":"hi"}],"max_output_tokens":50}'

# 2. 代理端到端验证
curl -s -X POST "http://127.0.0.1:8791/responses" \
  -H "Authorization: Bearer $ARK_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-v4-pro-260425","input":[{"role":"user","content":"hi"}],"max_output_tokens":50}'

# 直连成功 + 代理 400 → 代理 bug（见 Pitfall #2）
```

**ofox.io GPT**：
```bash
# 1. 连通性
curl -s "https://api.ofox.io/v1/models" \
  -H "Authorization: Bearer $OPENAI_API_KEY"

# 2. GPT-5.4-mini 调用
curl -s "https://api.ofox.io/v1/chat/completions" \
  -H "Authorization: Bearer $OPENAI_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"openai/gpt-5.4-mini","messages":[{"role":"user","content":"hi"}],"max_tokens":20}'
```

### 双 Provider 共存配置

保留两个 provider 定义，通过 `model_provider` 字段秒切：

```toml
# ~/.codex/config.toml
model_provider = "ofoxai"          # 主 provider：改这里秒切
model = "gpt-5.4-mini"
network_access = "enabled"

[model_providers.ofoxai]
name = "OfoxAI"
base_url = "https://api.ofox.io/v1"
env_key = "OPENAI_API_KEY"
wire_api = "responses"

[model_providers.volc]
name = "Volcano Engine"
base_url = "http://127.0.0.1:8791"   # 走代理
env_key = "ARK_API_KEY"
wire_api = "responses"
```

切换后必须重启 cc-connect：`systemctl --user restart cc-connect`

## 来源参考

- Claude Code 官方环境变量文档：code.claude.com/docs/zh-CN/env-vars
- GitHub Issue #26408：模型校验 Bug
- apiyi.com 博客：解决 Claude Code 配置第三方中转站模型找不到的 3 个方法（去掉 `/v1` 的关键来源）
- weelinking 官方文档：docs.weelinking.com/docs/scenarios/programming/claude-code
- Codex 官方文档（中文镜像）：codexdown.cn/docs/configuration/agents/ — AGENTS.md 层级叠加机制
- Codex 官方文档（中文镜像）：codexdown.cn/docs/getting-started/concepts/customization/ — 自定义概念（提示词、记忆、沙箱）

## 相关技能

- `codex-dispatch` — 南星调度星火（Codex CLI）执行编码任务的统一入口。涉及 cc-connect → Moon Bridge → DeepSeek 调度链路、故障排查原则、cg 快捷命令。当需要实际调度 Codex CLI 执行任务时使用该技能。
