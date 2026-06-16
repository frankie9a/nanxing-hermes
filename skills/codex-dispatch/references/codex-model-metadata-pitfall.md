# Codex 模型元数据缺失修复

## 症状

Codex CLI 启动时报错：

```
metadata for "deepseek-chat" not found
```

或模型调用返回 404 / unknown model，但 `curl http://127.0.0.1:8790/v1/models` 显示该模型存在。

## 根因

Codex CLI v0.139+ 使用 `wire_api = "responses"`（OpenAI Responses API）。Moon Bridge 的 `/v1/responses` 端点对某些模型名（如 `deepseek-chat`）可能返回不完整的元数据，或路由到不同的上游模型（实测 `deepseek-chat` 被路由到 `deepseek-v4-flash`）。

## 修复

**方案 A（推荐）：切换到 Moon Bridge 主模型**

将 Codex config 中的模型从 `deepseek-chat` 改为 `deepseek-v4-pro`（Moon Bridge 设计的主模型）：

```toml
# ~/.codex/config.toml
model = "deepseek-v4-pro"   # ← 替换 deepseek-chat

[models_metadata]
"deepseek-v4-pro" = { context_window = 131072, max_output_tokens = 8192 }
```

同时更新 `tui.model_availability_nux`：

```toml
[tui.model_availability_nux]
"deepseek-v4-pro" = 1
```

**方案 B：补全元数据**（如必须用原模型）

```toml
[models_metadata]
"deepseek-chat" = { context_window = 65536, max_output_tokens = 8192, supports_vision = false }
```

## 验证

```bash
# 1. 确认 Moon Bridge 模型列表包含目标模型
curl -s http://127.0.0.1:8790/v1/models | python3 -c "import sys,json; [print(m['slug']) for m in json.load(sys.stdin)['models']]"

# 2. 测试 Responses API 端点
curl -s -X POST http://127.0.0.1:8790/v1/responses \
  -H 'Content-Type: application/json' \
  -d '{"model":"deepseek-v4-pro","input":"say hi","max_output_tokens":10}'

# 3. Codex CLI 启动测试
echo "hi" | codex exec
```

## 实战案例（2026-06-16）

南星 Codex 配置 `model = "deepseek-chat"` → 启动报 `metadata not found` → 改为 `deepseek-v4-pro` + 补全 models_metadata → 恢复正常。
