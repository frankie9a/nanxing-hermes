# Codex CLI Image Input 兼容性速查

## 问题现象

Codex CLI 调用 image 相关 tool（如 `view_image`）时报错：

```json
{"error":{"code":"InvalidParameter","message":"Model do not support image input."}}
```

## 根因

Codex CLI 将图片以 `image_url`（base64 data URI）形式通过 `input` 数组传入请求。部分模型/ provider 不支持多模态输入。

## 兼容性矩阵

| Provider | 模型 | 支持 image input？ | 备注 |
|----------|------|-------------------|------|
| 火山引擎 | deepseek-v4-pro-260425 | ❌ 不支持 | 返回 `InvalidParameter` |
| 火山引擎 | deepseek-v4-flash-260425 | ❌ 不支持 | 同上 |
| ofox.io | openai/gpt-5.4 | ✅ 支持 | 原生 vision |
| ofox.io | openai/gpt-5.4-mini | ✅ 支持 | 原生 vision |
| OpenAI 官方 | gpt-5.5 | ✅ 支持 | 原生 vision |

## 排查步骤

1. 确认报错来源：检查是否为火山引擎等 provider 返回的 API 错误（非 Codex CLI 本地错误）
2. 检查 session 日志：`~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl` 中搜索 `input_image`
3. 确认触发操作：Codex 是否调用了 `view_image`、`screenshot` 或其他 image tool

## 修复方案

- **方案 A（推荐）**：切换至支持 vision 的模型（如 ofox.io GPT 系列、OpenAI 官方）
- **方案 B**：在 Codex 会话中避免使用 image 相关 tool

## 相关 Pitfall

见 `SKILL.md` → Part 3 → "Pitfall #6：deepseek-v4-pro 不支持 image input"
