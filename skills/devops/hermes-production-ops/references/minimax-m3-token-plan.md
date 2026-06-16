# MiniMax M3 Token Plan 配置要点

## Key 格式差异

| 类型 | 前缀 | 用途 |
|------|------|------|
| 按量付费 API Key | `sk-` | 标准 API 调用 |
| Token Plan 订阅 Key | `sk-cp-` | Token Plan 专属，月度订阅 |

## 端点差异

| 端点 | 认证 | 兼容性 |
|------|------|--------|
| `https://api.minimaxi.com/v1` | Bearer Token | 原生，推荐 |
| `https://api.minimaxi.com/anthropic` | Bearer Token | Anthropic 兼容层，不推荐用于 M3 |

**结论**：Token Plan Key + 原生 `/v1` 端点是官方推荐组合。

## Hermes 配置

```yaml
providers:
  minimax-cn:
    base_url: https://api.minimaxi.com/v1
    api_key: sk-cp-xxxx  # Token Plan Key，直接写入
    default_model: MiniMax-M3
model:
  default: MiniMax-M3
  provider: minimax-cn
```

## 验证命令

```bash
curl -s https://api.minimaxi.com/v1/chat/completions \
  -H "Authorization: Bearer sk-cp-xxxx" \
  -H "Content-Type: application/json" \
  -d '{"model":"MiniMax-M3","messages":[{"role":"user","content":"hi"}],"max_tokens":20}'
# 期望：200 OK，response 含 <think> 标签（推理模型特征）
```

## M3 vs M2.7

| 维度 | M2.7 | M3 |
|------|------|-----|
| 上下文窗口 | 200K | 1M |
| 推理模式 | 直接回复 | `<think>` 推理后再答 |
| Terminal-Bench | — | 66.0% |
| 速度 | 基准 | 15x |
