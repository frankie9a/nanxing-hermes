# Markdown → 规范Word 转换（原生python-docx构建）

> 日期：2026-06-14 实战验证
> 触发：pandoc直转Word质量不达标（表格丢失、代码块误识别、格式混乱）

## 问题：Pandoc直转为何不可用于中文业务文档

| Pandoc问题 | 表现 | 根因 |
|-----------|------|------|
| 表格大量丢失 | 36个表格仅识别2个 | md文件带行号前缀(`1|`、`2|`)被误判为代码块 |
| ASCII流程图保留 | 未转换为可读格式 | pandoc不处理box-drawing字符 |
| 段落样式混乱 | Source Code/Body Text混用 | pandoc基于英文排版规则 |
| 页面无规范边距 | 默认Letter | 中文业务文档需A4+国标边距 |

## 正确做法：Python脚本原生构建

### 总体流程

```
干净Markdown文件（无行号前缀）
  → Python解析为元素列表（标题/表格/代码块/段落）
  → python-docx逐个渲染
  → 规范Word文档
```

### 解析规则

```python
# 标题：^#{1,3}\s+(.+)$  → heading元素
# 表格：连续 |...|...| 行 → table元素（跳过分隔行）
# 代码块：```...``` → code元素
# 段落：连续非空非特殊行 → para元素
```

### 渲染规则

| Markdown元素 | Word渲染 | 样式 |
|-------------|---------|------|
| `# 标题` | 居中段落 | 22pt 粗体 |
| `## 标题` | 正文段落 | 15pt 粗体，段前18pt |
| `### 标题` | 正文段落 | 12pt 粗体灰色 |
| `|...|` 表格 | `doc.add_table()` | Light Grid Accent 1，表头粗体9pt |
| ASCII流程图（含┌└├│） | 缩进段落 | Consolas 8pt 灰色 |
| 普通代码块 | 缩进段落 | Consolas 8pt |
| 正文 | 段落 | 微软雅黑10.5pt，1.5倍行距 |

### 页面设置

```python
section.top_margin = Cm(2.54)
section.bottom_margin = Cm(2.54)
section.left_margin = Cm(3.18)   # 装订线
section.right_margin = Cm(3.18)
```

## 去AI味在Word层面的处理

不要在Markdown层面做完再去AI味再转Word（容易引入行号污染）。正确顺序：
1. 从干净Markdown构建Word（本方法）
2. 在Word中遍历所有`paragraph.runs`和`table.cells`做文本替换

```python
for p in doc.paragraphs:
    for run in p.runs:
        for old, new in REPLACEMENTS:
            run.text = run.text.replace(old, new)
```

## 实战数据（黄金富氢水V2.1）

| 指标 | Pandoc | Python原生 |
|------|--------|-----------|
| 文件大小 | 39KB | 65KB |
| 表格数 | 2 | **36** |
| 段落数 | 22 | 176 |
| 标题识别 | 3 | 41 |
| 交付可用 | ❌ | ✅ |

## 避免的陷阱

- **行号污染**：`read_file`输出的行号前缀(`1|`)如果被`write_file`直接写入，会导致后续所有工具误判格式
- **pandoc假成功**：pandoc不报错但输出不可用——必须人工验证表格数量
- **execute_code无法访问docx样式**：sandbox中python-docx的`doc.styles['Heading 1']`可能KeyError，需在终端执行
