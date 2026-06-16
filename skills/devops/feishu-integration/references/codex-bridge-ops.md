# Codex Bridge Operations Reference

Absorbed from the former `codex-feishu-bridge` skill. This is the full reference for Codex-side operations of the Feishu↔Codex bridge.

## Architecture

```
飞书客户端
    ↕
cc-connect (v1.3.2, systemd --user)
    ↕
Codex CLI (~/.codex/config.toml)
    ↕
volc_proxy.py (127.0.0.1:8791)  ← only for volc provider
    ↕
火山引擎 /api/v3/responses
```

ofoxai goes directly to `api.ofox.io/v1`, bypassing the proxy.

## volc_proxy.py 三层已知根因（按概率排序）

| 错误 | 根因 | 修复 |
|------|------|------|
| `MissingParameter: input.status` | 火山引擎要求所有 input items 带 `status` 字段，代理只在 `previous_response_id` 存在时补 | 移除前置条件，无条件补 `status: 'completed'` |
| `unknown field "external_web_access"` | Codex CLI 的 `web_search` 工具内嵌 `external_web_access: false` 字段，按 type 过滤无法清除 | 遍历 tools 数组删除每个 tool 中的 `external_web_access` 内嵌字段 |
| `ToolNotOpen: web search` | 火山引擎账户未开通 Web Search | 控制台开通：console.volcengine.com/common-buy/CC_content_plugin |

## 代理当前过滤逻辑

```python
# 过滤工具类型
('external_web_access', 'web_search_preview', 'namespace')

# 清理工具内嵌字段
del tool['external_web_access']

# 保留 web_search（火山引擎原生支持）

# 删除顶层字段
['client_metadata']

# 补 status
所有 list 型 input items → status: 'completed'
```

## Provider 切换

### 一键切换脚本

```bash
~/.codex/switch-provider.sh volc    # → DeepSeek V4 Pro（火山引擎）
~/.codex/switch-provider.sh ofoxai  # → GPT-5.4-mini（ofoxai）
```

脚本执行：Codex config + cc-connect model + cc-connect 重启 + volc_proxy 启停。

### 飞书指令映射

- "切DeepSeek"或"切GPT" → 执行对应脚本
- 同 provider 内切换模型用飞书端 `/model` 命令
- **不要在飞书 Codex 端发 `/provider` 命令**（未实现，会被当普通文本）

### cc-connect model 同步

cc-connect config.toml 有独立 `model` 字段，切换时必须同步：

```bash
sed -i 's/^model = ".*"/model = "deepseek-v4-pro-260425"/' ~/.cc-connect/config.toml
systemctl --user restart cc-connect
```

## ARK_API_KEY 环境变量

cc-connect 通过 systemd env drop-in 注入 key，但 SSH 登录 shell 不自动加载。

**修复**：`~/.bashrc` 追加：

```bash
KEY=$(grep ARK_API_KEY ~/.codex/volc_env | cut -d= -f2)
echo "export ARK_API_KEY=$KEY" >> ~/.bashrc
```

## 配置文件速查

| 文件 | 用途 |
|------|------|
| `~/.codex/config.toml` | Codex CLI 主配置 |
| `~/.codex/profiles/volc-deepseek-pro.toml` | DeepSeek V4 Pro profile |
| `~/.codex/profiles/volc-deepseek-flash.toml` | DeepSeek V4 Flash profile |
| `~/.codex/profiles/ofoxai-gpt-current.toml` | GPT-5.4-mini profile |
| `~/.codex/volc_proxy.py` | 火山引擎过滤代理 |
| `~/.codex/volc_env` | ARK_API_KEY 存储 |
| `~/.cc-connect/config.toml` | cc-connect 桥接配置 |
| `~/.codex/KB-codex-feishu-ops.md` | 完整知识库文档 |
| `~/.codex/switch-provider.sh` | Provider 切换脚本 |

## 关键约束

- `wire_api = "responses"` — 火山引擎必须用 Responses API
- `network_access = "enabled"` — Codex 搜索能力依赖此设置
- volc_proxy.py 必须在 :8791 运行（volc provider 时）
- cc-connect 切换 provider 后必须 restart
- 不要在飞书 Codex 端发 `/provider` 命令（未实现，会被当普通文本）

## Pitfalls

- **`external_web_access` 是工具内嵌字段，不是工具类型** — 按 type 过滤无法清除，必须遍历 tools 数组删除
- **volc-deepseek-pro.toml 历史版本 base_url 可能是 8792** — 实际代理端口是 8791
- **cc-connect config 的 model 字段会覆盖 Codex config** — 切换 provider 时必须同步两处
- **火山引擎 web_search 需要额外开通** — 即使 API 接受 web_search 工具类型，账户未开通也会 ToolNotOpen
- **ReasoningSummaryDelta without active item 是 Codex CLI 的 stderr 噪音** — 不影响功能输出
- **models_metadata 缺失导致 fallback 警告** — DS V4 Pro/Flash 不在 Codex CLI 内置模型目录，需在 config.toml 中显式添加 `[models_metadata]` 段，含 context_window 和 max_output_tokens，否则 Codex 使用 fallback metadata 可能影响上下文窗口计算

## switch-provider.sh 参考

The actual script lives at `~/.codex/switch-provider.sh`. Its logic is:

1. Update Codex config.toml (model, profile, base_url)
2. Update cc-connect config.toml model field
3. Stop/start volc_proxy.py (if switching to volc) or kill it (if switching away)
4. Restart cc-connect daemon
5. Verify with a test message
