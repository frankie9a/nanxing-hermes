# Codex Desktop × GPT Plus 最佳实践指南

> 基于 OpenAI 官方文档、社区实战经验、老唐南星服务器 Codex CLI 运行数据
> 生成日期：2026-06-04 | 适用：Codex Desktop v26.527 + GPT Plus OAuth

## Token 节省策略

### 四段式提示词（避免多轮修正）
| 要素 | 含义 | 示例 |
|------|------|------|
| Goal | 要改变/构建什么 | "优化登录页移动端布局" |
| Context | 相关文件（用@提及） | "@src/pages/login.tsx" |
| Constraints | 架构/规范/禁止事项 | "不改接口，不引入新UI库" |
| Done when | 完成标准 | "375px下按钮不溢出，测试通过" |

### 推理强度分档
| 任务 | 推荐 | 说明 |
|------|------|------|
| 改文案/调样式 | 低 | 秒级响应 |
| 常规开发 | **中**（默认）| 性价比最优 |
| 复杂调试/架构 | 高 | token消耗大 |
| 跨文件重构 | 最高 | 仅必要时 |

### AGENTS.md 精简
- 简短准确 > 冗长模糊
- 发现 Codex 反复犯错→复盘→更新 AGENTS.md
- 主文件精简，具体内容放独立 .md 引用
- 月省 7.5~30 万 token（按每天 5 次新会话估算）

### Appshots（macOS 双 Command）+ 浏览器标注
- UI调整/报错/配置界面用截图代替文字描述
- 样式调整用浏览器标注精确指定数值
- 前端调整从平均 4 轮压缩到 1 轮

## 业务价值提升

### Goal 模式：长任务自动化
`/goal` 持续工作数小时，批量改造多个页面/大规模重构，减少 80% 重复性开发。

### Plan 模式：复杂任务先规划
`/plan`（Shift+Tab）先收集上下文→提澄清问题→制定计划→再动手，杜绝 90% 方向性错误。

### Skill 封装
重复工作流 → SKILL.md，不依赖长提示词或反复来回。

### 代码审查自动化
`/review` 支持 PR/未提交改动/指定 commit，OpenAI 内部 100% PR 经 Codex 审查。

### 让 Codex 自测自查
生成代码→跑测试→定位修复→报告结果+风险，从"看起来能跑"升级为"验证过的交付"，减少返工 60%。

## 配置模板

```toml
# ~/.codex/config.toml
model_provider = "openai"          # Plus OAuth
model = "gpt-5.4-mini"
model_reasoning_effort = "medium"  # 默认中档

# ofo 备用（独立 env_key 避免被 OAuth 清空）
[model_providers.ofoxai]
name = "OfoxAI"
base_url = "https://api.ofox.io/v1"
env_key = "OFOXAI_API_KEY"
wire_api = "responses"
```

## AGENTS.md 模板
```markdown
# 项目结构: src/ tests/ docs/
# 命令: pnpm install | dev | test | lint
# 规范: TS strict, Tailwind only, 不改 src/api/
# 禁止: 不引入新依赖, 不改变目录结构
# 完成: 编译通过 + 测试通过 + 无无关文件改动
```

## 实战案例

1. **南星 Token 节省 73%**：instructions.md 约束 + cc-connect tool/thinking_messages=false + progress_style=compact
2. **四段式提示词**：从 5~8 轮对话压缩到 1~2 轮
3. **Plan 模式**：2 分钟规划 vs 25 分钟直接动手+回退+重来
4. **AGENTS.md**：规范违反率从 15~30% 降至 <5%

## 检查清单
- [ ] 精简 AGENTS.md（全局+项目级）
- [ ] 四段式提示词（Goal/Context/Constraints/Done when）
- [ ] 默认推理强度 medium
- [ ] 复杂任务先 /plan
- [ ] 长任务用 /goal
- [ ] 让 Codex 跑测试验证
- [ ] ofo 备用 provider（独立 env_key）
- [ ] 复用工作流封装 Skill
- [ ] 前端优先 Appshots + 浏览器标注
