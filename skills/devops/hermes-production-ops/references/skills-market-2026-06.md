# Skills 市场调研数据 — 2026年6月

## 数据来源
- Hermes Skills Hub official: 50 skills
- skills.sh 社区注册表: 200+ skills
- clawhub: 50+ skills

## 已安装 Skills 盘点（77个）

### 飞书/Lark 生态（13个）
lark-base, lark-calendar, lark-contact, lark-doc, lark-drive, lark-im, lark-mail, lark-minutes, lark-shared, lark-sheets, lark-task, lark-vc, lark-wiki

### 代码开发（11个）
claude-code, codex, opencode, github-*, test-driven-development, systematic-debugging, python-debugpy, node-inspect-debugger, plan, spike, writing-plans

### MLOps（10个）
dspy, llama-cpp, vllm, huggingface-hub, evaluating-llms-harness, audiocraft, segment-anything, outlines, obliteratus, hermes-dbh/dbo

### DevOps（6个）
feishu-integration, hermes-config-change-workflow, hermes-gateway-diagnosis, hermes-production-ops, log-cleanup, webhook-subscriptions

### 文档/生产力（8个）
powerpoint, nano-pdf, ocr-and-documents, notion, google-workspace, airtable, linear, maps

## 能力缺口

| 缺口领域 | 严重程度 | 说明 |
|----------|----------|------|
| 飞书多维表格 (Bitable) | 高 | 已有 lark-base，但无专门 bitable 技能 |
| Markdown → PPTX 转换 | 高 | 有 powerpoint builtin，但无 markdown-to-pptx |
| 报告生成/数据可视化 | 中 | 有 concept-diagrams，但无专门 report-generator |
| Web 搜索增强 | 中 | 有 searxng-search，但无 duckduckgo-search |
| 向量数据库 | 中 | 无 chroma/faiss/pinecone 等 RAG 基础设施 |
| Web 爬虫 | 中 | 无 scrapling 等现代爬虫工具 |
| Excel 高级操作 | 中 | 有 lark-sheets，但无 excel-author |

## 候选 Skills 评估（20→10）

### 初筛 20 个
1. pptx-author (official) — PowerPoint 生成
2. excel-author (official) — Excel 工作簿构建
3. feishu-bitable (skills.sh) — 飞书多维表格
4. scrapling (official) — Web 爬虫
5. duckduckgo-search (official) — 免费搜索
6. chroma (official) — 向量数据库
7. qdrant-vector-search (official) — 向量搜索
8. code-wiki (official) — 代码文档化
9. concept-diagrams (official) — SVG 图表
10. instructor (official) — 结构化数据提取
11. watchers (official) — RSS/API 监控
12. rest-graphql-debugger (official) — API 调试
13. ai-slides (skills.sh) — AI 幻灯片
14. beautiful-mermaid (skills.sh) — Mermaid 美化
15. antv-g2-chart (skills.sh) — 数据可视化
16. notion-api (skills.sh) — Notion 集成
17. AI Data Analysis (clawhub) — 数据分析
18. fastmcp (official) — MCP 服务器管理
19. honcho (official) — 记忆管理
20. web-pentest (official) — 安全测试

### 过滤为 10 个（按业务价值）

| 优先级 | Skill | 核心价值 |
|--------|-------|----------|
| P1 | pptx-author | 补齐文档交付闭环 |
| P1 | excel-author | 财务分析、数据报表 |
| P1 | feishu-bitable | 多维表格=数据库+看板 |
| P2 | scrapling | 网络数据采集 |
| P2 | duckduckgo-search | 增强搜索能力 |
| P2 | chroma | RAG 基础设施 |
| P2 | code-wiki | 代码文档化 |
| P3 | concept-diagrams | SVG 图表 |
| P3 | instructor | 结构化提取 |
| P3 | watchers | 监控告警 |

## 安装命令参考

```bash
# P1
hermes skills install official/finance/pptx-author
hermes skills install official/finance/excel-author
hermes skills install skills-sh/larksuite/open-feishu-bitable

# P2
hermes skills install official/research/scrapling
hermes skills install official/research/duckduckgo-search
hermes skills install official/mlops/chroma
hermes skills install official/software-development/code-wiki

# P3
hermes skills install official/creative/concept-diagrams
hermes skills install official/software-development/instructor
hermes skills install official/devops/watchers
```

## 注意事项
- GitHub API 限制：未认证 60/小时，认证后 5000/小时
- 社区技能质量参差不齐，建议先 inspect 再 install
- 部分技能有额外依赖（如 python-pptx, openpyxl）
