# 社区 Codex Skills 评估导入方法论

> 2026-06-04 基于本次会话三个技能评估实战提炼

## 评估框架

遇到社区推荐的 Codex skill 时，按以下步骤评估：

### 第一步：识别实质

- 是**可安装 Skill 文件**（`.codex/skills/xxx/SKILL.md`）还是**方法论原则**？
- 如果是方法论（如 Karpathy Guidelines），不导入——融入 `instructions.md` 即可
- 如果是 Skill 文件，进入下一步

### 第二步：判断 Desktop vs CLI 适用性

| 场景特征 | 推荐目标 |
|----------|---------|
| 需要 GUI（浏览器截屏、视觉标注） | Desktop 优先（已内置） |
| 长任务、跨会话恢复、cron 自动化 | CLI/服务器优先 |
| 文件持久化、多 Agent 共享 | CLI/服务器优先 |
| 需要 WSL/沙箱权限 | 评估后决定 |

### 第三步：与现有架构对比

- 已有 Skill 是否覆盖了同样需求？
- `instructions.md` / `AGENTS.md` 是否已部分覆盖？
- 如果已有替代 → 不导入，仅标注方法论可补充
- 如果互补 → 导入并说明如何协同

### 第四步：安装验证

**对于 Codex CLI（南星等）**：
```bash
# 推荐方式：手动获取 .codex 适配版 SKILL.md → 放置到技能目录
mkdir -p ~/.codex/skills/<skill-name>
# 从 GitHub 获取 Codex 适配版（优先 .codex/skills/ 变体）
curl -sL 'https://api.github.com/repos/<owner>/<repo>/contents/.codex/skills/<skill>/SKILL.md' \
  | python3 -c "import sys,json,base64; d=json.load(sys.stdin); print(base64.b64decode(d['content']).decode())" \
  > ~/.codex/skills/<skill-name>/SKILL.md
```

**对于 Codex Desktop（Windows）**：
```powershell
# 放置到 %USERPROFILE%\.codex\skills\<skill-name>\SKILL.md
```

### 第五步：验证生效

1. 重启 Codex 会话
2. 发送触发词（skill 的 `description` 中描述的场景）
3. 确认 Codex 自动加载了 skill 并应用了其行为

---

## 本次三个技能评估结论（可复用模板）

### 案例 1：Agent Browser
- **实质**：浏览器自动化 Skill
- **Desktop**：✅ 已有（Appshots + Browser Annotations 内置）
- **CLI**：⚠️ Playwright 已部署，但 headless 场景有限
- **结论**：Desktop 不导入（已有），CLI 不导入（场景不匹配）

### 案例 2：Planning with Files
- **实质**：OthmanAdi/planning-with-files v2.43.0 — 文件化计划追踪
- **Desktop**：🔶 可选（v3.0 指令已部分覆盖）
- **CLI**：✅ 高价值（Goal 模式天然互补，cron 跨会话恢复）
- **安装**：手动获取 `.codex/skills/planning-with-files/SKILL.md` → `~/.codex/skills/planning-with-files/`
- **与现有架构协同**：Goal 模式进度不丢失 + PAM 计划文件可跨 Agent 共享
- **结论**：CLI 导入

### 案例 3：Kapala Guidelines
- **实质**：Andrej Karpathy 的 AI Coding 方法论原则（非 Skill 文件）
- **四大原则**：①按任务选模型 ②重构工作流 ③人机分工 ④实用技巧
- **结论**：不导入。核心思想已融入 v3.0 指令和 GPT Plus 最佳实践指南

---

## 注意事项

- **原始仓库不可达**（GitHub 克隆超时）→ 通过 API 获取内容
- **多平台适配**：优先获取 `.codex/` 变体（Codex 专用 hook 格式），其次用 `skills/` 通用版
- **版本意识**：留意 SKILL.md 的 `version` 字段，后续更新时重新获取
