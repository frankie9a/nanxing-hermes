# Codex CLI Memory Update Workflow

When the Codex environment changes (model, provider, proxy, server state), Codex CLI's "memory" files become stale — causing it to give wrong advice (e.g., "start volc_proxy" when it's been deprecated).

## Files to Update (all 5)

| File | Purpose | Priority |
|------|---------|----------|
| `~/.codex/instructions.md` | Read on every session start | **Highest** — must have current env at top |
| `~/.codex/AGENTS.md` | Long-term rules + environment section | High |
| `~/.codex/memories/preferences.md` | User prefs + active work items + model map | High |
| `~/.codex/memories/pitfalls.md` | Verified solutions, deprecated components | High |
| `~/.codex/profiles/daily.toml` | Active model config (model_provider, base_url) | Medium |

## Update Checklist

Whenever a model/provider/proxy change occurs:

- [ ] **instructions.md**: Add "当前环境" section at top with API endpoint, model, deprecated components
- [ ] **AGENTS.md**: Update "当前环境" section (## 六) + "活跃工作项" + "飞书端输出规则"
- [ ] **preferences.md**: Update "当前活跃工作项" + "模型使用习惯" sections
- [ ] **pitfalls.md**: Add entry for deprecated component (e.g., "volc_proxy 已废弃 → moon-bridge")
- [ ] **profiles/daily.toml**: Update model_provider, model, base_url, env_key

## Key Pattern: Mark old components as DEPRECATED

Don't just remove references — add explicit deprecation notes so Codex knows NOT to use them:

```markdown
- **volc_proxy（127.0.0.1:8791）**：已废弃停用，不要尝试启动
```

Without this, Codex will discover the old config files and try to "help" by suggesting they be restarted.

## Codex飞书端 Output Rules

Add to `AGENTS.md` to prevent verbose tool-call displays in Feishu:

```markdown
### 飞书端输出规则
**这是运行在飞书消息里的 Codex，不是终端 Codex。**
- ❌ 禁止展示工具调用详情：不要输出"🔧 工具 #10: Bash"、"🧾 Bash"、"🟢 状态: completed"等格式
- ❌ 禁止回显命令原文：不要复制粘贴执行的命令到回复中
- ✅ 工具调用结果只用于内部判断，回复中只给结论
- ✅ 简单确认"在"只需回复"在"，不需要工具调用
- ✅ 状态检查用 1-2 个工具即可，不要用 10+ 次调用
```
