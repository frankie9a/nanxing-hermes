# Codex Desktop AGENTS.md 配置指南

> 2026-06-05 | 适用 Codex Desktop v26.601 + GPT-5.4/5.5

## 文件位置

| 层级 | Windows 路径 | 作用 |
|------|-------------|------|
| **全局层** | `%USERPROFILE%\.codex\AGENTS.md` | 所有项目通用 |
| **项目层** | `<项目根目录>\AGENTS.md` | 覆盖/叠加全局规则 |

## 文件查找顺序（每个目录）

1. `AGENTS.override.md`
2. `AGENTS.md`
3. 备用文件名（如 `TEAM_GUIDE.md`、`.agents.md`，需在 config.toml 中配置 `project_doc_fallback_filenames`）

## 大小限制

默认 32 KiB（`project_doc_max_bytes`），超过后不再加载更多文件。

## 与 CLI 的区别

| | Desktop | CLI |
|--|---------|-----|
| 提示词文件 | `AGENTS.md` | `instructions.md` |
| 机制 | 官方原生 | 自定义扩展 |
| 层级叠加 | ✅ 全局+项目级 | ❌ 单文件 |
| 大小限制 | 32 KiB | 无 |

## 验证加载

启动 Codex 后输入：
```
List the instruction sources you loaded.
```

预期输出包含：`~/.codex/AGENTS.md`

## v3.1 提示词结构

```markdown
# 老唐 Codex Desktop 协同规则 v3.1

## 一、交互铁律（硬约束）
- 三轮交付制（需求→方案→终稿）
- 禁止渐进式询问
- 输出极简主义

## 二、风格保留条款（不压制 GPT-5.5 能力）
- 推理深度保留
- 专业判断权保留
- 输出格式弹性

## 三、用户偏好（记住并应用）
- 决策风格
- 交互禁忌
- 活跃工作项

## 四、Token 节省规则

## 五、收尾沉淀
```

## 关键设计原则

**约束的是"交互行为"，不是"思维过程"**：
- GPT-5.5 可以内部做充分推理
- 但输出时必须一次性给完整结果
- 不允许拆成多轮渐进交付
