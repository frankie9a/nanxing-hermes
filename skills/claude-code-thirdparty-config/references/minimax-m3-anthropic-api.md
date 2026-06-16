# MiniMax M3 — Claude Code Anthropic API 配置（Linux 服务器）

> MiniMax 官方提供 Anthropic 兼容端点，Claude Code 可直接接入，无需代理。

## 环境变量（`~/.bashrc` 持久化）

**仅需 3 条**（微光服务器生产验证）：

```bash
export ANTHROPIC_BASE_URL="https://api.minimaxi.com/anthropic"
export ANTHROPIC_AUTH_TOKEN="<MINIMAX_API_KEY>"
export ANTHROPIC_MODEL="claude-sonnet-4-7-20250514"
```

> 不需要设 `ANTHROPIC_DEFAULT_SONNET/OPUS/HAIKU_MODEL`、`API_TIMEOUT_MS`、`AUTO_COMPACT_WINDOW` 等额外变量。

## ⚠️ 关键坑：模型名必须是 `claude-sonnet-4-7-20250514`

**禁止使用 `MiniMax-M3`**！MiniMax Anthropic 端点只识别 `claude-sonnet-4-7-20250514` 作为模型名。使用 `MiniMax-M3` 会返回：

```
API Error: 402 insufficient balance (1008)
```

这**不是余额不足**，是模型路由失败。Token Plan key 即使余额充足也会报此错。

## 验证

```bash
source ~/.bashrc
claude -p "你好" 2>&1 | head -20
# 成功则正常输出，失败则见 402 误报
```

## 与 settings.json 方式对比

| 方式 | 适用场景 | 配置文件 |
|------|----------|----------|
| `~/.bashrc` env vars | Linux 服务器（SSH/远程桌面） | 全局环境变量 |
| `settings.json` env block | Windows 本地 Claude Code | `%USERPROFILE%\\.claude\\settings.json` |

## 注意

- `ANTHROPIC_BASE_URL` **不加 `/v1` 后缀**（Claude Code 自动追加）
- Token Plan Key 格式：`sk-cp-...`（按量付费）vs `sk-...`（订阅制）
- M3 是推理模型，支持 1M 上下文
