# 南星日常模型使用策略（2026-06-01）

> 完整提案见飞书云盘：项目文档 → `daily-model-usage-proposal-20260601.md`

## 三层分层

| 层级 | 模型 | 角色 | 成本模式 |
|------|------|------|---------|
| 🥇 Kimi | kimi-for-coding | coding 主力（管饱） | 99元/月套餐 |
| 🥈 DeepSeek V4 Pro | deepseek-v4-pro | 推理尖兵（按量） | 入¥3/出¥6 per M |
| 🥉 DeepSeek V4 Flash | deepseek-v4-flash | 快速通道（按量） | 入¥0.3/出¥0.6 per M |

## 决策矩阵

| 任务 | 模型 | 原因 |
|------|------|------|
| 写代码/Debug/CI | Kimi | 套餐固定成本 |
| 战略分析/复杂推理 | DeepSeek V4 Pro | reasoning 刚需 |
| 翻译/摘要/格式化 | DeepSeek V4 Flash | 省 Pro token |
| 多模型差异萃取 | DeepSeek V4 Pro | 深度 reasoning |

## Codex 飞书端

| 主力 | 火山引擎 DeepSeek V4 Pro | `volc` provider → 本地代理 :8791 |
| 备选 | ofox.io GPT-5.4-mini | `ofoxai` provider → 直连 |
| 切换规则 | 火山余额 < 3元 → 切 ofox | 老唐说"切GPT"/"切DeepSeek" |

## 兜底链

```
deepseek-v4-pro → kimi-for-coding → deepseek-v4-flash
```
