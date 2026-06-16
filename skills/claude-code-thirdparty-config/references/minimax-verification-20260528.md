# MiniMax Token Plan + Codex CLI 验证记录（2026-05-28）

## 背景

老唐（用户）的 Kimi API 按量付费已欠费停用，Kimi Code Plan 又因白名单限制无法被 Codex CLI 调用。探索 MiniMax Token Plan 作为替代方案。

## MiniMax Provider 配置

### Hermes 内置配置（从插件源码提取）

```python
minimax_cn = ProviderProfile(
    name="minimax-cn",
    aliases=("minimax-china", "minimax_cn"),
    api_mode="anthropic_messages",
    env_vars=("MINIMAX_CN_API_KEY",),
    base_url="https://api.minimaxi.com/anthropic",
    auth_type="api_key",
    default_aux_model="MiniMax-M2.7",
)
```

### Codex CLI config.toml 配置

```toml
model_provider = "minimax-cn"
model = "MiniMax-M2.7"
model_reasoning_effort = "medium"
network_access = "enabled"
disable_response_storage = true

[model_providers.minimax-cn]
name = "MiniMax China"
base_url = "https://api.minimaxi.com/anthropic"
env_key = "MINIMAX_CN_API_KEY"
wire_api = "responses"
requires_openai_auth = true
```

## 待验证项

### 1. MiniMax 是否支持 Responses API？

Codex CLI v0.130+ 强制使用 `wire_api = "responses"`。MiniMax 的 `/anthropic` 端点是否实现了 Responses API 尚不确定。

验证命令：
```bash
curl -s -X POST -H "Authorization: Bearer $MINIMAX_CN_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"MiniMax-M2.7","input":"hi","max_output_tokens":10}' \
  https://api.minimaxi.com/anthropic/v1/responses
```

**预期结果：**
- 200 → MiniMax 支持 Responses API，Codex CLI 可直连
- 404 → 不支持，需要中转站或代理

### 2. 微光服务器的 MiniMax Key 是否可用？

微光备份配置（`config.weiguang.production-stable-20260528.bak`）中 minimax-cn provider 未显式配置 api_key，说明通过环境变量 `MINIMAX_CN_API_KEY` 注入。

需要老唐提供该 Key 或从微光服务器获取。

### 3. Codex CLI 非 TTY 限制

即使 MiniMax API 支持，Codex CLI 在服务器非交互式环境中仍会报错 `stdin is not a terminal`。需要通过 `script` 命令或 expect 伪造 TTY。

## 已知限制

| 限制 | 说明 |
|------|------|
| Codex CLI 需 TTY | 非交互式环境需 `script -q -c` 伪造 |
| Responses API 兼容性 | 待验证 MiniMax 是否支持 |
| 环境变量依赖 | 需 `MINIMAX_CN_API_KEY` |

## 下一步

1. 获取 MiniMax CN API Key
2. 验证 Responses API 端点
3. 如支持，配置 Codex CLI 测试
4. 如不支持，评估中转站方案或改用其他模型
