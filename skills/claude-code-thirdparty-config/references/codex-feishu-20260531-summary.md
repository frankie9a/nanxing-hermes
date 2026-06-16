# Codex 飞书端 2026-05-31 运维知识库摘要

> 来源：`~/.codex/KB-codex-feishu-ops.md`（完整版）

## volc_proxy.py 三轮修复回顾

| # | 现象 | 根因 | 修复 |
|---|------|------|------|
| ① | `MissingParameter: input.status` | 代理只在续接时补 status | 移除 `previous_response_id` 条件 → 无条件补 |
| ② | `unknown field "external_web_access"` | `web_search` 工具内嵌 `external_web_access:false` 属性，type 过滤无效 | 遍历 tools 删除内嵌字段 |
| ③ | `ToolNotOpen: web search` | 火山引擎账户未开通 | 控制台开通 |

## 最终代理逻辑

```python
# 两项过滤 + 一项注入
# 1. 过滤工具类型: external_web_access, web_search_preview, namespace
# 2. 剥离内嵌字段: del tool['external_web_access']
# 3. 补 status: 所有 input items → status:'completed'
# 保留: web_search（火山引擎原生支持）
```

## 切换方案

- **同 provider 内**：飞书端 `/model deepseek-v4-pro-260425` ↔ `/model deepseek-v4-flash-260425`
- **跨 provider**：`~/.codex/switch-provider.sh volc|ofoxai`（改 Codex + cc-connect + 重启 + 代理启停）
- **飞书指令**：老唐说 `切DeepSeek` 或 `切GPT`

## 关键文件

| 文件 | 用途 |
|------|------|
| `~/.codex/volc_proxy.py` | 火山引擎过滤代理（端口 8791） |
| `~/.codex/config.toml` | Codex CLI 当前配置 |
| `~/.cc-connect/config.toml` | cc-connect 桥接配置（model 字段需同步） |
| `~/.codex/switch-provider.sh` | DeepSeek ↔ GPT 一键切换 |
| `~/.codex/KB-codex-feishu-ops.md` | 完整运维文档 |
| `~/.codex/profiles/volc-deepseek-pro.toml` | DeepSeek V4 Pro 配置模板 |
| `~/.codex/profiles/ofoxai-gpt-current.toml` | GPT-5.4-mini 配置模板 |
| `~/.config/systemd/user/cc-connect.service.d/env.conf` | systemd 环境变量注入 |
