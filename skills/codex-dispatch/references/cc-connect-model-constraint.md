# cc-connect 模型名约束

## 问题

cc-connect 通过 `config.toml` 中的 `model` 字段指定传递给 Codex CLI 的模型名。该模型名**必须**与当前代理层接受的模型名一致，否则 Codex CLI 会报错。

## 约束矩阵（当前）

| 代理层 | 生产状态 | 接受的模型名 | cc-connect model 值 |
|--------|----------|-------------|---------------------|
| Moon Bridge | **当前生产** | `deepseek-v4-pro`, `deepseek-v4-flash`, `deepseek-chat` | `deepseek-v4-pro` |
| volc_proxy v5 | 已停用 | `deepseek-v4-pro`, `deepseek-v4-flash` | — |

## 常见报错

```
❌ 错误: unexpected status 404 Not Found: unknown model: "deepseek-v4-pro"
```

**根因**：Moon Bridge 未配置该模型（`/v1/models` 返回模型列表中没有该模型名）。

## 诊断

```bash
# 1. 检查 Moon Bridge 支持的模型
curl -s http://127.0.0.1:8790/v1/models

# 2. 如果缺少 cc-connect 请求的模型 → 更新 Moon Bridge config
```

## 修复

### Moon Bridge 配置更新（三处必须同步）

在 `~/.moon-bridge/config.yml` 中：

```yaml
providers:
  deepseek:
    offers:
      - model: deepseek-v4-pro      # ← 添加
      - model: deepseek-v4-flash    # ← 添加
      - model: deepseek-chat

models:
  deepseek-v4-pro:                   # ← 添加
    context_window: 131072
    max_output_tokens: 8192

routes:
  deepseek-v4-pro:                   # ← 添加
    model: deepseek-v4-pro
    provider: deepseek
```

### cc-connect 模型名

```bash
# 编辑 ~/.cc-connect/config.toml
model = "deepseek-v4-pro"

# 重启生效
systemctl --user restart cc-connect
```

## 代理切换时的配置联动

| 配置位置 | 键 | 说明 |
|----------|-----|------|
| `~/.cc-connect/config.toml` | `model` | cc-connect 告诉 Codex CLI 用什么模型 |
| `~/.codex/config.toml` | `base_url` | Codex CLI 连哪个代理 |
| 代理配置（Moon Bridge） | offers/models/routes | 代理层接受的模型名列表（三处必须一致） |

## 历史修复记录

| 日期 | 变更 | 原因 |
|------|------|------|
| 2026-06-08 | Moon Bridge 部署，model=`deepseek-chat` | 替代 volc_proxy，仅 deepseek-chat 可用 |
| 2026-06-09 | Moon Bridge 扩展为 3 模型，cc-connect→`deepseek-v4-pro` | 报 404 unknown model，原仅 deepseek-chat |
