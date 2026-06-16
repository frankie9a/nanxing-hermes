# optional-skills 目录缺失修复记录

## 问题描述

Hermes v0.14.0 通过 `uv pip install hermes-agent` 安装后，`hermes skills install` 命令失败，提示无法从任何源获取技能。

## 根因分析

1. `hermes skills install` 使用 `OptionalSkillSource` 类
2. `OptionalSkillSource._fetch_skill()` 调用 `get_optional_skills_dir()`
3. `get_optional_skills_dir()` 查找顺序：
   - `HERMES_OPTIONAL_SKILLS` 环境变量
   - `~/.hermes/optional-skills/`
4. PyPI 包未包含 `optional-skills/` 目录，导致两个路径都不存在

## 修复方案对比

| 方案 | 复杂度 | 持久性 | 推荐度 |
|------|--------|--------|--------|
| 手动克隆 | 低 | 中（需手动更新） | ⭐⭐⭐ |
| 环境变量 | 低 | 低（会话级） | ⭐⭐ |
| 源码安装 | 中 | 高 | ⭐⭐⭐⭐ |

## 验证命令

```bash
# 确认目录存在
ls ~/.hermes/optional-skills/finance/pptx-author/SKILL.md

# 确认安装成功
hermes skills install pptx-author

# 确认技能可用
hermes skills list | grep pptx
```

## 相关代码路径

```
hermes_cli/skills_hub.py:2357+  OptionalSkillSource._fetch_skill()
hermes_cli/skills_hub.py:2320+  get_optional_skills_dir()
```

## 时间线

- 2026-06-06：首次发现，PyPI v0.14.0 确认缺失
- 2026-06-06：创建 `skills-hub-troubleshooting` skill 记录此问题
