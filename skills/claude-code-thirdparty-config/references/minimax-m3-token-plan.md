# MiniMax M3 Token Plan 完整配置指南

> 适用：MiniMax ¥119/月 Token Plan + Anthropic 兼容端点
> 日期：2026-06-12

## 核心原则

`settings.json` 是 Claude Code 的**唯一权威配置源**。`.bashrc` 里的 `ANTHROPIC_*` 环境变量会覆盖它，必须清空。

## 完整 settings.json 模板

```json
{
  "env": {
    "DISABLE_AUTOUPDATER": "1",
    "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1",
    "CLAUDE_CODE_DISABLE_NONSTREAMING_FALLBACK": "1",
    "CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS": "1",
    "CLAUDE_CODE_EFFORT_LEVEL": "high",
    "ANTHROPIC_BASE_URL": "https://api.minimaxi.com/anthropic",
    "ANTHROPIC_AUTH_TOKEN": "sk-cp-<你的TokenPlanKey>",
    "ANTHROPIC_MODEL": "MiniMax-M3",
    "ANTHROPIC_DEFAULT_OPUS_MODEL": "MiniMax-M3",
    "ANTHROPIC_DEFAULT_SONNET_MODEL": "MiniMax-M3",
    "ANTHROPIC_DEFAULT_HAIKU_MODEL": "MiniMax-M3"
  },
  "permissions": {
    "allow": ["Read", "Write", "Edit", "Glob", "Grep", "Bash(python3 *)", "Bash(node *)", "Bash(ls *)", "Bash(cat *)", "Bash(mv *)", "Bash(mkdir *)", "Bash(chmod *)", "Bash(pip *)", "Bash(curl *)"],
    "defaultMode": "auto"
  },
  "theme": "dark",
  "disableBuiltinTools": ["WebSearch"]
}
```

## 必做检查清单（部署时逐条验证）

1. **清空 `.bashrc` 所有 `ANTHROPIC_*` 环境变量** — 它们会覆盖 `settings.json`，导致 402/模型名错误
   ```bash
   sed -i '/^export ANTHROPIC/d' ~/.bashrc && source ~/.bashrc
   ```

2. **4 个 DEFAULT 全部指向 `MiniMax-M3`** — opus/sonnet/haiku 三档都 fallback 到 M3，任一缺失会导致 Claude Code 切模型时走错路径

3. **`disableBuiltinTools: ["WebSearch"]`** — 禁用 Claude Code 内置 WebSearch，强制走 MCP SearXNG（国内网络更稳定）

4. **先用 curl 直连验证 key 有效**，再启动 Claude Code：
   ```bash
   curl -s https://api.minimaxi.com/anthropic/v1/messages \
     -H "x-api-key: sk-cp-<KEY>" \
     -H "anthropic-version: 2023-06-01" \
     -H "content-type: application/json" \
     -d '{"model":"MiniMax-M3","max_tokens":10,"messages":[{"role":"user","content":"hi"}]}'
   ```
   预期返回包含 `"model":"MiniMax-M3"` 的 JSON。

## 诊断速查表

| 症状 | 根因 | 修复命令 |
|------|------|----------|
| `402 insufficient balance` | `.bashrc` 残留旧 key 覆盖 `settings.json` | `sed -i '/^export ANTHROPIC/d' ~/.bashrc && source ~/.bashrc` |
| CC 仍用 MiniMax-M2.7 | `settings.json` 写入失败或未保存（`cat >` 命令可能未执行） | `python3 -c "import json;d=json.load(open('$HOME/.claude/settings.json'));print(d['env']['ANTHROPIC_MODEL'])"` |
| 启动画面显示旧模型 | 会话缓存未刷新 | Claude Code 内执行 `/model MiniMax-M3` |
| CC 用 WebSearch 而非 MCP SearXNG | `disableBuiltinTools` 未配置 | 在 `settings.json` 添加 `"disableBuiltinTools": ["WebSearch"]` |

## 安全红线（6/9老唐定）

以下稳定性配置**不可删除**：
- `DISABLE_AUTOUPDATER=1`
- `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`
- `CLAUDE_CODE_DISABLE_NONSTREAMING_FALLBACK=1`
- `CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS=1`
- `CLAUDE_CODE_EFFORT_LEVEL=high`

## Python 一键写入脚本

```bash
python3 -c "
import json
cfg = {
    'env': {
        'DISABLE_AUTOUPDATER': '1',
        'CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC': '1',
        'CLAUDE_CODE_DISABLE_NONSTREAMING_FALLBACK': '1',
        'CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS': '1',
        'CLAUDE_CODE_EFFORT_LEVEL': 'high',
        'ANTHROPIC_BASE_URL': 'https://api.minimaxi.com/anthropic',
        'ANTHROPIC_AUTH_TOKEN': 'sk-cp-<KEY>',
        'ANTHROPIC_MODEL': 'MiniMax-M3',
        'ANTHROPIC_DEFAULT_OPUS_MODEL': 'MiniMax-M3',
        'ANTHROPIC_DEFAULT_SONNET_MODEL': 'MiniMax-M3',
        'ANTHROPIC_DEFAULT_HAIKU_MODEL': 'MiniMax-M3'
    },
    'permissions': {
        'allow': ['Read','Write','Edit','Glob','Grep','Bash(python3 *)','Bash(node *)','Bash(ls *)','Bash(cat *)','Bash(mv *)','Bash(mkdir *)','Bash(chmod *)','Bash(pip *)','Bash(curl *)'],
        'defaultMode': 'auto'
    },
    'theme': 'dark',
    'disableBuiltinTools': ['WebSearch']
}
with open('$HOME/.claude/settings.json','w') as f:
    json.dump(cfg,f,indent=2,ensure_ascii=False)
print('done')
"
```
