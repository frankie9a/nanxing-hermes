---
name: codex-dispatch
description: 南星 Hermes 调度星火（Codex CLI）执行编码任务的统一入口
version: 1.5.0
triggers:
  - 写代码
  - 改代码
  - 跑脚本
  - 调试
  - 重构
  - 部署
  - 批量任务
  - codex
  - 星火
---

# 星火调度 Skill

## 角色定位

南星 Hermes 是调度中枢，星火是执行手。
老唐只提需求，不直接操作星火。

## 决策逻辑

```
用户请求 → 南星 Hermes 判断
    ├─ 查询/分析/对话/记忆 → 南星自己回答
    └─ 编码/改文件/跑脚本/部署 → 派给星火
```

### 派工条件（满足任一即派星火）

- 涉及文件系统操作（创建/修改/删除文件）
- 需要写代码（Python/Bash/JS/等）
- 需要运行脚本或命令
- 需要调试程序
- 需要重构代码
- 需要部署服务
- 批量处理任务

### 混合调研模式（南星搜索 + 星火撰报告）

当任务需要网络调研 + 生成报告，而 `web_search` 不可用时：
1. **南星**用 execute_code + SearXNG 代理搜集信息（`hermes-production-ops` → `references/searxng-research-fallback.md`）
2. 将搜索结果整理为派工 prompt 的上下文
3. **星火**基于上下文生成最终报告（Markdown/Word/PPT）
4. 南星验证输出 → 飞书云盘交付

⚠️ 大规模调研报告（8 维度 + 3000 字+）可能需要 30-60 分钟，用 `background=true` + `notify_on_complete=true`。

**Fallback**：若星火超过 15 分钟无输出（进程 0% CPU + 无网络连接），杀进程，南星直接用已搜集信息出报告。同时排查根因（`ps`/`lsof`/`strace`/`journalctl` 四件套）。常见根因：Codex CLI 参数方式传 prompt（陷阱 H）、Moon Bridge 无 HTTP 超时（陷阱 K）。

### 南星自己处理的条件

- 查询状态（磁盘、进程、日志）
- 分析数据（不修改文件）
- 对话、解释、建议
- 记忆管理
- 任务调度（不执行）

## 调用方式

星火 (Codex CLI) 通过 Moon Bridge (:8790) 访问 DeepSeek Anthropic 端点。
⚠️ **版本策略**：Codex CLI 当前 v0.139.0（2026-06-10 从 v0.135 升级，volc_proxy SSE 阻塞已消除，Moon Bridge 完全兼容）。升级：`npm install -g @openai/codex@0.139.0`；回滚：`npm install -g @openai/codex@0.135.0`。
- **Moon Bridge**：端口 8790，systemd **system service** `/etc/systemd/system/moon-bridge.service`（2026-06-14 强化：`Restart=always`, `RestartSec=15`, `TimeoutStopSec=30`, `TimeoutStartSec=30`，防端口冲突+僵死）
- **Moon Bridge 模型**：`deepseek-v4-pro`、`deepseek-v4-flash`、`deepseek-chat`、`kimi-for-coding`（2026-06-13 新增 Kimi）
- **DeepSeek Key**：`DEEPSEEK_API_KEY`（`sk-ae226...`，35字符，在 `~/.hermes/.env` 中定义），在 Moon Bridge config.yml 中直接配置 ✅
- **volc_proxy**：已停用 disabled（端口 8791）
- **cc-connect 模型**：`deepseek-v4-pro`（`~/.cc-connect/config.toml` 中的 `model` 字段）
- **cc-connect → moon-bridge → DeepSeek Anthropic 端点**：全链路模型名必须一致，任一环节不匹配→404 unknown model
- ⚠️ **模型元数据陷阱**：Codex CLI `wire_api = "responses"` 时，`deepseek-chat` 等非主模型可能报 `metadata not found`，应使用 `deepseek-v4-pro`（Moon Bridge 主模型）。详见 [`references/codex-model-metadata-pitfall.md`](references/codex-model-metadata-pitfall.md)。

### Moon Bridge（生产部署，替代 volc_proxy）

**Moon Bridge**（Go 实现，GitHub: ZhiYi-R/moon-bridge）是当前生产环境的 Responses API 协议转换代理，已于 2026-06-08 部署并验证通过。

**架构**：
```
Codex CLI → Moon Bridge (:8790) → DeepSeek Anthropic 端点 (api.deepseek.com/anthropic)
```

- **上游协议**：DeepSeek **Anthropic 兼容端点**（`api.deepseek.com/anthropic`），非 Chat Completions
- **关键差异**：Moon Bridge 的 SSE 响应包含 `sequence_number` + `type` 字段，这是 volc_proxy 缺失并被 Codex CLI v0.135 拒绝的根因
- **安装**：Go 1.26+（snap），`go build -buildvcs=false -o moon-bridge ./cmd/moonbridge`
- **配置**：`/home/agentuser/.moon-bridge/config.yml`
- **systemd**：`/etc/systemd/system/moon-bridge.service`，`Restart=always`
- **API Key**：系统级 service 使用 `sk-ae226992fe0d45b581e7a1ea8bc33f49`（DeepSeek key，env 变量名为 `ARK_API_KEY` 仅因历史兼容，实际为 DeepSeek key）
**验证**（2026-06-10 更新，v0.139 兼容）：

```bash
# ✅ v0.139 Responses API 测试通过（Moon Bridge 支持 /v1/responses 端点）
curl -X POST http://127.0.0.1:8790/v1/responses -H 'Content-Type: application/json' \
  -d '{"model":"deepseek-v4-pro","input":"say hi","max_output_tokens":20}'
# → {"object":"response","status":"completed",...}

# Chat Completions 端点不可用（Moon Bridge 仅支持 Responses API）
# curl http://127.0.0.1:8790/v1/chat/completions → 404 page not found

# 查看 Moon Bridge 支持的模型
curl -s http://127.0.0.1:8790/v1/models
# → deepseek-v4-pro, deepseek-v4-flash, deepseek-chat

# Codex CLI exec 验证通过（v0.139，wire_api = "responses"）
cd /home/agentuser/projects && echo 'say hi' | codex exec
# → exit 0, output "Hi"
```

**Codex 配置**：`~/.codex/config.toml` 中 `base_url = "http://127.0.0.1:8790/v1"`

**volc_proxy 已停用**：`sudo systemctl stop volc_proxy && sudo systemctl disable volc_proxy`

详见 [`references/moon-bridge-deployment.md`](references/moon-bridge-deployment.md)。

**cc-connect 模型名约束**：cc-connect `config.toml` 中的 `model` 字段必须与当前代理层接受的模型名一致。详见 [`references/cc-connect-ops.md`](references/cc-connect-ops.md)。

**moon-bridge system_prompt 注入**：API 层注入行为约束，解决 AGENTS.md 在 cc-connect 路径下不生效的问题。详见 [`references/moon-bridge-system-prompt.md`](references/moon-bridge-system-prompt.md)。

**API Key 轮换**：Key 泄露或到期后的标准替换流程。详见 [`references/api-key-rotation.md`](references/api-key-rotation.md)。

**VS Code SSH Codex CLI 配置**：VS Code Remote SSH 会话中 Codex CLI 的 `env_key` + `models_catalog.json` 修复，详见 [`references/vscode-ssh-codex-setup.md`](references/vscode-ssh-codex-setup.md)。

| 版本 | 流式模式 | send_response 时机 | 协议 | Connection头 | 结果 |
|------|---------|-------------------|------|-------------|------|
| v4 | 火山透传+buffered | urlopen后 | HTTP/1.1 | 透传上游 | ✅（火山原生快） |
| v5 | DeepSeek+buffered | urlopen后 | HTTP/1.1 | - | ❌ 15s首事件→超时 |
| v6 | DeepSeek+逐事件flush | urlopen后 | HTTP/1.1 | - | ❌ BrokenPipeError |
| v7 | DeepSeek+逐事件flush | urlopen前 | HTTP/1.1 | - | ❌ hang(keep-alive) |
| v10 | DeepSeek+逐事件flush | urlopen前 | HTTP/1.1 | close | ❌ Codex CLI拒绝 |
| v11 | DeepSeek+逐事件flush | urlopen前 | HTTP/1.0 | 默认close | ❌ 同样拒绝 |
| **Moon Bridge** | Anthropic协议翻译 | — | HTTP/1.1 | — | **✅ 全链路通过** |

## 调用方式

### 老唐入口：`cg` / `ck` 命令（氛围式编程）

**⚠️ 实现优先级陷阱（2026-06-16）**：`cg`/`ck` 存在两处实现——`.local/bin/` 脚本（真正执行的）和 `.bashrc` alias（冗余）。PATH 中 `.local/bin` 优先，bash alias 被静默覆盖。**修改 `cg`/`ck` 必须改 `.local/bin/` 下的脚本文件**，改 bashrc 无效。`.bashrc` 中不应有重复的 alias 定义，避免混淆。

```bash
# ✅ 权威来源（真正执行的）
~/.local/bin/cg   # → exec timeout 600 codex exec --sandbox danger-full-access --skip-git-repo-check "$@"
~/.local/bin/ck   # → exec timeout 600 codex exec -m kimi-for-coding -c 'model_provider="kimi"' --sandbox danger-full-access --skip-git-repo-check "$@"

# ❌ 冗余（被 .local/bin 覆盖，应删除或仅留注释）
# ~/.bashrc: alias cg='codex-go'  # ← 不生效，.local/bin/cg 优先
```

- **cg** = DeepSeek V4 Pro（131K 上下文），日常主力
- **ck** = Kimi K2.7 Code（262K 上下文），长文档/大文件分析
- **用法**：`cg <自然语言需求>` —— 零参数，不用记 flag
- **sandbox**：`danger-full-access`（可读写文件、执行命令）
- **skip-git-repo-check**：防止非 git 目录报错
- **工作目录**：在哪个目录执行 `cg`，Codex CLI 就在哪个目录操作

**示例**：
```bash
cd ~/projects/codex-home/佛文化珠宝线上运营合作
cg 帮我把方案文档做一轮评审和优化
```

## 星火内部调度（headless exec）

Codex CLI v0.139 **没有 `--approval-mode` 参数**，直接传 prompt。

### ⚠️ 关键：必须用 stdin 管道传 prompt！

**禁止**使用命令行参数方式（`codex exec "$(cat task.txt)"`）——Codex CLI v0.139 对参数中的换行符解析有 bug，会输出 `Reading additional input from stdin...` 然后永久挂起（2026-06-13 实战翻车，星火僵死 40 分钟）。

✅ **正确方式**（三选一）：

```bash
# 方式1: stdin 重定向（推荐）
cd /home/agentuser/projects && codex exec < /tmp/starfire-task.txt 2>&1

# 方式2: cat 管道
cat /tmp/starfire-task.txt | codex exec

# 方式3: 单行简短 prompt 可用参数（但不推荐用于多行任务）
codex exec "简短任务描述"
```

### 根因分析（2026-06-13）
- 测试复现：3 种传参方式均在 15s 超时，但 stdin 方式能正确显示 `Reading prompt from stdin...` 并开始处理
- 命令行参数方式显示 `Reading additional input from stdin...` 后挂起
- 根因：Codex CLI v0.139 对命令行参数中的换行符/Shell 特殊字符未能完整解析，判定 prompt 不完整后尝试从 stdin 补充——background 模式下 stdin 已 EOF → 无限等待

模型通过 `~/.codex/config.toml` 中的 `model` 和 `model_providers` 控制。

## cc-connect 消息流架构（2026-06-10）


## Kimi Coding Plan Provider（2026-06-13 更新：新增 Codex CLI 路径）

Kimi 有两个不同端点，容易混淆：

| Provider | API 端点 | 格式 | Key 变量 | 状态 |
|----------|---------|------|---------|------|
| `kimi-code` | `api.kimi.com/coding/` | Anthropic Messages | `${KIMI_API_KEY}` | ✅ **Coding Plan（正确）** |
| `kimi-coding` | `api.moonshot.ai/v1` | OpenAI Chat | 硬编码 | ❌ 按量付费（已删除） |

同一把 key 在两个端点行为不同：`api.kimi.com/coding/` 通过，`api.moonshot.ai/v1` 拒绝。需用 Coding Plan 专用端点。

### Hermes 路径（南星已有）

```yaml
providers:
  kimi-code:
    api_key: ${KIMI_API_KEY}
    base_url: https://api.kimi.com/coding/
    default_model: kimi-for-coding
```

### Codex CLI 路径（星火，2026-06-13 新增）

Kimi Coding Plan 端点使用 **Anthropic Messages** 协议，Codex CLI 使用 **Responses API**（OpenAI 格式），无法直连。通过 Moon Bridge 协议转译桥接：

```
Codex CLI → Moon Bridge (:8790) → api.kimi.com/coding/v1/messages
```

**Moon Bridge 配置**（`~/.moon-bridge/config.yml`）：

```yaml
providers:
  kimi:
    base_url: "https://api.kimi.com/coding/"
    api_key: "sk-kimi-..."    # 硬编码，不支持 ${VAR}
    version: "2023-06-01"
    user_agent: "moonbridge/1.0"
    offers:
      - model: kimi-for-coding

models:
  kimi-for-coding:
    context_window: 262144
    max_output_tokens: 8192
    display_name: "Kimi K2.7 Code"

routes:
  kimi-for-coding:
    model: kimi-for-coding
    provider: kimi
```

**Codex CLI 配置**（`~/.codex/config.toml`）：

```toml
[model_providers.kimi]
name = "Kimi"
base_url = "http://127.0.0.1:8790/v1"
env_key = "HOME"
wire_api = "responses"
requires_openai_auth = false

[models_metadata]
"kimi-for-coding" = { context_window = 262144, max_output_tokens = 8192 }
```

**验证**：

```bash
# 1. Moon Bridge 层面
curl -s -X POST http://127.0.0.1:8790/v1/responses \
  -d '{"model":"kimi-for-coding","input":"hi","max_output_tokens":10}'

# 2. Codex CLI 层面
cd /home/agentuser/projects && echo "hi" | codex exec -m kimi-for-coding -c 'model_provider="kimi"'
```

**使用方式**（老唐）：

```bash
# 默认 DeepSeek
cg 帮我写个脚本

# 切换 Kimi
cg -c 'model_provider="kimi"' -m kimi-for-coding 重构这段代码
```

⚠️ `--model-provider` flag 不存在，必须用 `-c 'model_provider="kimi"'` 覆盖配置。

## cc-connect 消息流架构（2026-06-10）

飞书端 Codex 的消息流与终端 Codex CLI 完全不同：

```
老唐 → 飞书 → cc-connect → moon-bridge(:8790) → DeepSeek API
```

**关键差异**：
- AGENTS.md、instructions.md、profiles/*.toml 在 cc-connect 路径下 **不会被读取**
- 对 Codex 行为的约束必须通过 moon-bridge 的 `system_prompt`（API 层注入）实现
- cc-connect 的 `tool_messages = false` 不一定完全抑制工具消息渲染，可配合 `silent = true`

### moon-bridge system_prompt 注入

在 `~/.moon-bridge/config.yml` 的 `defaults` 下添加：

```yaml
defaults:
  model: "deepseek-v4-pro"
  max_tokens: 8192
  system_prompt: |
    ## 安全红线
    - 禁止读取或输出包含 API_KEY、SECRET 的文件
    ## 飞书端输出规则
    - 禁止展示工具调用格式：🔧 工具 #N、🧾 Bash、🟢 状态
    - 禁止回显命令原文
    - 简单确认直接回复，零工具调用
```

### cc-connect 消息精简

```toml
[projects.platforms.options]
tool_messages = false
thinking_messages = false
progress_style = "compact"
silent = true                # 更强的消息抑制（2026-06-10 新增）
```

**注意**：`tool_messages = false` 对 Codex agent type 的控制有限。配合 `silent = true` 可进一步抑制工具消息。最根本的方案是 moon-bridge `system_prompt` 注入（见上节）。

**微光 Codex 部署**（2026-06-11 ✅ 已完成）：DeepSeek 后端，Moon Bridge 转接。详见 [`references/remote-codex-moon-bridge-deploy.md`](references/remote-codex-moon-bridge-deploy.md)。GPT Plus 路径因 API 余额不足已弃用（见 [`references/weiguang-codex-gptplus.md`](references/weiguang-codex-gptplus.md)）。

**微光双 Agent 环境**（2026-06-11 ✅）：Codex CLI + Claude Code 并行，`cg`/`ck` shell 快捷命令（bash 函数，自动 git-init），分工策略。详见 [`references/weiguang-dual-agent-setup.md`](references/weiguang-dual-agent-setup.md)。

**远程服务器 Codex + Moon Bridge + DeepSeek 部署模式**（2026-06-10 实战验证）：目标服务器无需 OpenAI API 余额，通过 Moon Bridge 转接 DeepSeek API。涵盖二进制传输（gzip+SSH 管道）、配置同步（含 API key）、Codex v0.139 兼容性、端到端验证。详见 [`references/remote-codex-moon-bridge-deploy.md`](references/remote-codex-moon-bridge-deploy.md)。

**跨服务器 API Key 安全同步**：禁止凭截断显示手打 key，必须从源文件 yaml 解析完整 key 后管道传输。详见 [`references/cross-server-key-sync.md`](references/cross-server-key-sync.md)。

## 故障排查原则（老唐方法论）

**🚨 优先级：分析 → 搜索 → 修改**。老唐极度反感"埋头改代码"式排障。

1. **先完整分析**：看清全链路状态（cc-connect → Codex CLI → volc_proxy → DeepSeek），用日志/进程/端口逐一验证
2. **搜索外部参考**：用 SearXNG 搜 GitHub issues、类似案例，不要闭门造车
3. **最小化变更**：一次只改一个变量，验证后再改下一个。不要 v4→v5→v6→v7→v8→v9 迭代
4. **只改必要的**：不要为了"更好"而引入额外变更。功能修复≠重构
5. **用 curl/Python 验证后再上 Codex CLI**：curl 测试通过 ≠ Codex CLI 通过，但要先确认协议层正确
6. **确认可用前不通知老唐测试**：老唐明确禁止在未确认链路正常前要求他测试。curl/本地验证全链路通过后，再报告结果。
7. **不宣称"找到根因"除非端到端验证通过**：单点测试通过 ≠ 全链路修复。必须完整验证（curl + Codex CLI exec + 如涉及云服务则走完整链路）后才能断言。

### ⚠️ 禁止行为

- ❌ **未经验证就宣称"找到根因"**：必须端到端验证通过后才能断言修复。单点测试通过 ≠ 全链路修复。
- ❌ **"埋头改代码"式迭代**：不分析就改代码（v4→v5→v6...），每次改动引入新变量，永远定位不到根因。
- ❌ **curl 通过就认为修好了**：curl 测试通过只说明协议层正确，Codex CLI Rust 二进制可能有额外的格式/解析要求。

#### 陷阱 G：Codex exec 内 `pip install` 网络不通

**症状**：Codex exec 中 `pip install <pkg>` 失败，`Could not find a version`。
**根因**：南星服务器 pip 默认源在国内不通。
**修复**：让 Codex 改用系统已装的库（如 xlsxwriter 替代 openpyxl），或先在南星终端手动 `pip install --break-system-packages`。
**预防**：派工前预装已知依赖，或在 task prompt 中指明可用备选库。

### 常见陷阱总结

#### 陷阱 A：AGENTS.md 在 cc-connect 飞书路径下不生效

**症状**：在 AGENTS.md 写了飞书端输出规则，Codex 仍输出工具调用详情、回显命令。
**根因**：cc-connect → moon-bridge 路径不读取 `~/.codex/AGENTS.md`。
**修复**：通过 moon-bridge `system_prompt` 在 API 层注入约束。

#### 陷阱 B：moon-bridge 不支持 `${VAR}` 环境变量展开

**症状**：moon-bridge config 中 `api_key: "${DEEPSEEK_API_KEY}"` 导致 401。
**根因**：moon-bridge 不支持环境变量语法，将 `${DEEPSEEK_API_KEY}` 作为字面量传给上游。
**修复**：直接硬编码 key 到 config.yml，或通过 systemd `EnvironmentFile` + 直接注入。

#### 陷阱 C：API key 在飞书消息中泄露

**症状**：Codex 排查问题时 cat `.env` 文件，API key 完整输出到飞书。
**修复**：moon-bridge `system_prompt` 中加安全红线"禁止读取或输出包含 API_KEY 的文件"。如已泄露，换 key。

#### 陷阱 D：Codex v0.139 不再支持 `wire_api = "chat"`

**症状**：`Error loading config.toml: wire_api = "chat" is no longer supported.`
**根因**：Codex v0.139 仅支持 `wire_api = "responses"`，`chat` 协议已废弃。
**修复**：config.toml 中 provider 的 `wire_api` 改为 `"responses"`。Moon Bridge 的 `/v1/responses` 端点已验证兼容（2026-06-10）。
```toml
[model_providers.deepseek]
wire_api = "responses"   # ✅ v0.139+
# wire_api = "chat"      # ❌ v0.139 不再支持
```

#### 陷阱 E：Codex 自定义 provider 的 `env_key = "NONE"` 陷阱

**症状**：`ERROR: Missing environment variable: NONE`，Codex 把 `"NONE"` 当成环境变量名。
**根因**：Codex 的 `env_key` 字段是环境变量名引用，不是 placeholder。设为 `"NONE"` 时 Codex 真的会去读 `${NONE}`。
**修复**：对于 Moon Bridge 等本地代理（不需要 API key 认证），使用 `api_key = "noop"` 而非 `env_key`：
```toml
[model_providers.deepseek]
api_key = "noop"     # ✅ 本地代理不需要真实 key
# env_key = "NONE"   # ❌ 会被当环境变量名
```

#### 陷阱 F：跨服务器复制 API key 必须读源文件，不能凭记忆硬编码

**症状**：微光 Moon Bridge config 中的 DeepSeek key 报 401 `invalid`，南星同 key 正常。
**根因**：凭记忆手打 key 时中间字符出错（`sk-3cab59bb...` vs 正确的 `sk-3caec6f...`），仅前后缀相同。
**修复**：使用 `execute_code` 读取源服务器配置文件，通过 yaml 解析提取完整 key，直接写入目标服务器配置。永远不要凭记忆或截断显示（`sk-3ca...162b`）手打 API key。
详见 [`references/cross-server-key-sync.md`](references/cross-server-key-sync.md)。

## Hermes 脚本化查询（`-z / --oneshot`）· 2026-06-12 发现

当需要以非交互方式查询南星 Hermes（如微光中间件 SSH 调南星），使用 `-z` oneshot 模式：

```bash
# 基础用法
hermes -z "问题" -m deepseek-v4-pro --provider deepseek --yolo

# 输出：纯文本回复，无 banner、无 spinner、无 session_id
# 适合脚本/管道/SSH 远程调用
```

```bash
# 南星 bridge 脚本（微光 SSH 调用入口）
# ~/.hermes/scripts/nanxing-reply.sh
#!/bin/bash
VENV=/home/agentuser/.hermes/hermes-agent-v0.14.0/venv/bin/hermes
$VENV -z "$1" -m deepseek-v4-pro --provider deepseek --yolo 2>/dev/null
```

**与 `hermes chat -q` 的区别**：

| 命令 | 输出 | 适用 |
|------|------|------|
| `hermes chat -q` | 交互式 TUI（即使 piped） | ❌ 脚本不可用 |
| `hermes -z` / `hermes --oneshot` | 纯文本回复 | ✅ 脚本/管道/SSH |

### 端到端交付工作流（2026-06-12 验证，2026-06-14 增强）

完整链路：老唐需求 → 南星分析 → 派工星火 → 星火编码 → 南星验证 → 飞书云盘交付

### 流程

```
1. 南星分析需求 → 提取结构化任务（维度、输出格式、约束）
2. 编写派工 prompt（写到 /tmp/starfire-task-*.txt，用空行分隔要求）
   2a. 预估输出 >20KB → 自动启用长文档策略（分章写入）
3. codex exec < /tmp/starfire-task-*.txt → 星火自行读取源文件、编码（⚠️ stdin重定向，非命令行参数）
4. 南星验证输出：ls -lh + 内容抽样 + 上传飞书云盘
   ⚠️ 若用 read_file→write_file 复制文件，需先 strip 行号前缀：
     re.sub(r'^\s*\d+\|', '', text, flags=re.MULTILINE)
   否则行号污染会导致 pandoc/markdown 解析器误判格式。
5. 交付老唐（link + SCP 指令）
6. (可选) 去AI味优化 → 转Word → 二次交付 V2.1
```

### 派工 prompt 模板

```markdown
## 任务
{一句话描述}

## 源文件
{绝对路径，星火自行读取}

## 输出要求
1. 文件名：{绝对路径}
2. 内容结构：
   - {结构要点}
3. {格式要求}

## 特别要求
- {技术约束，如用 xlsxwriter 不用 openpyxl}
- 公式要可直接计算（不是硬编码数值）
- 在 {目标目录} 下操作
```

### 长文档策略（预估输出 >20KB 时启用）

当方案文档/报告预估超过 20KB 时，在派工 prompt 中追加以下约束，防止 kimi write_file JSON 截断（陷阱 L）：

```markdown
## ⚠️ 分章写入约束（必遵守）

你必须逐章生成，每完成一章立即写入文件（用 cat >> file << 'EOF' 或 write_file），
然后再生成下一章。每章 5000-8000 字符。不要等全部写完再一次性写入。

每步写入后运行 wc -l 确认文件增长。
```

预估公式：章节数 × 3000-5000 字/章。超过 6 章或 20KB 预估时自动启用。

### 常见陷阱

#### 陷阱 G：pip 网络不通时用预装替代库

**症状**：`pip install openpyxl` 报 `Name or service not known`。
**根因**：南星服务器出站网络受限，PyPI 不可达。
**修复**：xlsxwriter 已预装在系统中，API 兼容，可直接替代 openpyxl 生成 Excel。

```python
import xlsxwriter  # ✅ 预装可用
# import openpyxl  # ❌ 需 pip 安装
```

#### 陷阱 I：patch 工具模糊匹配会截断 Moon Bridge 中的 API key

**症状**：用 `patch` 编辑 Moon Bridge config 后，DeepSeek 报 401 `Authentication Fails, Your api key: ****162b is invalid`。
**根因**：`read_file` 对 API key 做了显示截断（如 `sk-3ca...162b`），当这个截断值出现在 `patch` 的 `old_string` 中时，patch 的模糊匹配引擎会匹配到文件中的完整 key（`sk-3caec6f...d69162b`）并替换为截断版，导致 key 失效。
**修复**：用 `execute_code` + Python `open()` 读原始字节获取完整 key，从备份恢复。
**预防**：编辑含 API key 的配置文件时，`old_string` 用 key 行以外的上下文定位（如 provider 名、相邻字段），绝不包含 key 值。

#### 陷阱 J：Moon Bridge `systemctl restart` 残留旧进程

**症状**：`systemctl --user restart moon-bridge` 后 Moon Bridge 报 `bind: address already in use`，模型列表不更新。
**根因**：旧 Moon Bridge 进程未完全退出，端口 8790 仍被占用，新进程无法绑定，systemd 不断重试但每次都被旧进程阻塞。
**修复**：
```bash
pkill -f moon-bridge; sleep 2
systemctl --user reset-failed moon-bridge
systemctl --user start moon-bridge
```
**预防**：Moon Bridge 配置变更后，用 pkill + start 替代 restart。

#### 陷阱 L：Kimi write_file JSON 截断 — 单次内容超 30K 字符工具调用失败（2026-06-14 实战复现）

**症状**：kimi 通过 Codex CLI 生成超长文档时，连续报错：
```
ERROR codex_core::tools::router: error=failed to parse function arguments: EOF while parsing a string at line 1 column 31175
```
每次调用 write_file 都失败，进程运行 10 分钟后被 timeout 杀掉，输出文件不存在。

**根因链**：
```
kimi 一次性生成完整方案（8 章、预估 60K+ 字符）
  → Codex CLI 将 kimi 响应解析为工具调用 JSON
  → write_file 的 content 字段作为 JSON 字符串值超过 30K 字符
  → Codex 的 JSON 解析器在解析到 30K+ 位置时遇到截断 → EOF
  → 工具调用失败 → 重试 → 再次失败（5 轮 × 8192 tokens 全白费）
```

**修复（三层策略，优先级递减）**：

**① 分章逐一生成+写入（推荐，本次实战验证）**：
在派工 prompt 中明确要求：
```
你必须逐章生成，每完成一章立即用 write_file 写入，然后再生成下一章。
每章控制在 5000-8000 字符之间。
```

**② Shell heredoc 追加写入（fallback，kimi 第 2 轮自动采用）**：
kimi 在第 2 轮学会了用 `cat >> file << 'EOF'` 追加写入，完全避开了 write_file 工具的 JSON 大小限制。派工 prompt 中可以显式建议此方式。

**③ 预估输出量自动分段**：
派工前预估输出量（按需求章节数 × 平均 3000-5000 字/章），超过 20KB 预估时自动启用分章写入或 heredoc 策略。

**诊断信号**：
- `journalctl -u moon-bridge` 显示多轮 INFO `流式请求完成` 但 `output_tokens=8192`（每轮都是最大输出，说明在持续生成）
- `ls` 确认输出文件不存在
- 进程 exit code 124（timeout 600s）

详见 [`references/kimi-tool-call-json-truncation.md`](references/kimi-tool-call-json-truncation.md)。

#### 陷阱 M：Windows `pip download` 下载的是Windows wheel，Linux装不了（2026-06-14）

**症状**：在Windows上 `pip download livekit-agents` 后scp到Linux服务器，`pip install` 报平台不兼容。
**根因**：`pip download` 默认下载**当前平台**的wheel。Windows上跑→下载 `cp314-win_amd64.whl`，Linux需要 `manylinux_x86_64.whl`。
**修复**：从Linux服务器（如微光）执行 `pip download`：
```bash
ssh root@101.32.247.135 "pip3 download livekit-agents -d /tmp/pkgs/"
scp -r root@101.32.247.135:/tmp/pkgs/ ./
```
**预防**：依赖包下载始终在目标OS平台上执行。跨平台传输时优先用纯Python wheel（`*-none-any.whl`）或源码包（`.tar.gz`）。



**症状**：星火 (Codex CLI) 启动后约 40 分钟 CPU→0%，无网络活动，无输出，完全僵死不报错。
**诊断信号**：
- `ps aux` 显示进程存在但 CPU 0%、无网络连接
- `journalctl -u moon-bridge --since "..." --until "..."` 显示 Moon Bridge 在该时段仍在处理其他请求，说明自身存活
- `dmesg | grep -i oom` / `free -h` 排除 OOM killer
- `strace -p <pid>` 显示进程阻塞在 `read()` / `poll()` 上等待 socket 数据

**根因链**：
```
DeepSeek API 处理长文本+多轮搜索时挂起（不返回也不报错）
  → Moon Bridge 作为代理无 HTTP 超时配置（Go 默认 http.Client 超时=0 即无限等）
  → Codex CLI 从 Moon Bridge 读响应，也无限等待
  → 双层无超时保护 → 僵死
```

**修复**（2026-06-14 实战验证，三层防线）：

**① 治本 — Moon Bridge systemd 强化**（`/etc/systemd/system/moon-bridge.service`）：
```ini
Restart=always
RestartSec=15           # 5→15s，给旧进程释放端口时间
TimeoutStopSec=30       # 新增，强制杀端口占用
TimeoutStartSec=30      # 新增，启动超时兜底
```
注意：Moon Bridge config.yml **不支持 `timeout` 配置项**（Go HTTP 客户端硬编码无超时），systemd 层是唯一的超时入口。

**② 治标 — cg/ck 命令层 timeout 兜底**：
```bash
timeout 600 codex exec < /tmp/starfire-task.txt 2>&1
```
`cg`/`ck` 脚本已内置 `timeout 600`（10 分钟）。

**诊断四件套**（确认僵死根因的标准流程）：
1. `ps aux | grep codex` — 确认进程状态和 CPU 使用率
2. `journalctl -u moon-bridge` — 确认 API 代理层是否存活
3. `dmesg | grep -i oom` — 排除系统 OOM killer
4. `lsof -p <pid> | grep TCP` — 检查是否有残留 TCP 连接

详见 [`references/starfire-hang-root-cause-20260614.md`](references/starfire-hang-root-cause-20260614.md)。

## 与微光协同

- 南星不擅长 → 转交微光（通过 PAM 或飞书）
- 微光派来的 → 南星执行后回报微光
- 工单系统共享：`wiki-ai/00-专享/tasks.md`

## ACP 式显式代理路由

> **已吸收 `hermes-acp-orchestrator` 的全部内容。** 原独立 skill 已归档。

当需要将任务显式路由到特定 Agent（hermes 子代理 / Codex CLI / Claude Code）时，使用 `delegate_task` 并指定目标：

### 显式路由模式

```python
# 路由到 Hermes 子代理（默认）
delegate_task(goal="分析这份报告", context="...")

# 路由到 Codex CLI（编码任务）
delegate_task(goal="实现这个功能", context="...", acp_command="codex")

# 路由到 Claude Code（深度分析）
delegate_task(goal="审查这份代码", context="...", acp_command="claude-code")
```

### 并行批处理

```python
delegate_task(tasks=[
    {"goal": "测试覆盖率检查", "acp_command": "codex"},
    {"goal": "安全审计", "acp_command": "claude-code"},
    {"goal": "汇总结果", "toolsets": ["file"]}
])
```

**原则**：
- 始终提供 `context`（文件路径、约束、预期输出）
- 任务保持窄范，大目标拆为批处理
- 使用 `toolsets` 减少意外副作用
- 外部 Agent 的输出保持简洁、行动导向

## 相关技能

- `claude-code-thirdparty-config` — 第三方 Provider 配置合集（Claude Code Windows + Codex Desktop Windows + Codex CLI Linux）。当需要配置 Codex CLI 的第三方提供商（ofox.io、火山引擎）时使用该技能中的 Part 3。
