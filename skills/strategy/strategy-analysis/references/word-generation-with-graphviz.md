# Word 文档生成：Graphviz 流程图方案

> 日期：2026-06-14 实战验证
> 场景：黄金+富氢水 V2.1 规范 Word 交付
> 状态：✅ 生产就绪

## 背景

老唐要求将 Markdown 方案转成规范 Word 文档，其中包含大量 ASCII 流程图（10+）。经多轮迭代找到了可行方案。

## 方案演进（教训）

| 版本 | 方案 | 结果 | 失败原因 |
|------|------|------|---------|
| v1 | pandoc 直转 | ❌ | Markdown 表格被误识别为代码块 |
| v2 | python-docx 原生构建 | ❌ | 流程图转成 Word 表格——"反人性" |
| v3 | matplotlib 渲染 | ❌ | 中文字体缺失、比例失调 |
| v4 | Graphviz → PNG 嵌入 | ⚠️ | 比例过大、跨页截断 |
| **v5** | **Graphviz + 尺寸限制 + DPI 自适应** | ✅ | 生产就绪 |

## 核心原则

1. **流程图必须是真正的图片**（有框有箭头），不能用表格或 ASCII 凑合
2. **不跨页**：所有图片高度 ≤ 7 英寸（Word 页面可用空间）
3. **可读性优先**：节点文字清晰，布局合理
4. **DPI 自适应**：大图用高 DPI + 小字体 + 紧间距

## 技术栈

- `graphviz` (dot)：流程图布局引擎（`apt install graphviz`）
- `python-docx`：Word 文档构建
- `Pillow`：图片尺寸检测
- 中文字体：`WenQuanYi Zen Hei`

## Graphviz DOT 生成策略

### ASCII → DOT 解析

从 Markdown 代码块中的 ASCII 流程图（`┌└├│┬┴─` 框线字符）提取：
- 节点：`│xxx│` 模式
- 边：`─→` 箭头
- 标签：箭头上的文字

### DPI 自适应

| 节点数 | DPI | 字号 | 布局方向 | 间距 |
|--------|-----|------|---------|------|
| ≤12 | 200 | 11pt | LR（横向） | nodesep=0.3, ranksep=0.4 |
| 13-20 | 250 | 10pt | TB（纵向） | nodesep=0.25, ranksep=0.3 |
| >20 | 300 | 9pt | TB（纵向） | nodesep=0.15, ranksep=0.2 |

### 尺寸限制

在 Word 嵌入时：
- 最大高度 7.0 英寸（Word 一页内）
- 最大宽度 6.0 英寸
- 超过限制则等比缩放

## 复用脚本

`scripts/build-word-with-graphviz.py` — 完整构建脚本，从 Markdown 生成带流程图的规范 Word 文档。

### 用法

```bash
python3 scripts/build-word-with-graphviz.py
```

修改脚本顶部的 `V2_PATH` 和 `OUT_PATH` 指向实际文件。

### 功能

- Markdown 解析（标题/段落/表格/代码块）
- ASCII 流程图 → Graphviz DOT → 200-300dpi PNG
- python-docx 构建 Word（标题层级、原生表格、嵌入图片）
- 去 AI 味词级替换
- 页面设置（A4 标准边距）

## Mermaid 方案（备选）

Mermaid 语法更简洁，但 `@mermaid-js/mermaid-cli` 依赖 Puppeteer（无头 Chrome），在服务器上安装失败（浏览器下载超时）。Graphviz 更轻量（apt install 一步到位），作为首选方案。

## 陷阱记录

- **Graphviz Python API**：`graphviz.Source.attr()` 在 v0.21 不可用，DPI 需在 DOT 源码中设置
- **中文节点换行**：`\n` 在 DOT 字符串中需写成 `\\n`（Python 字符串 → DOT 文件 → 渲染）
- **replace_all 副作用**：patch 工具 replace_all=true 可能意外匹配多处
