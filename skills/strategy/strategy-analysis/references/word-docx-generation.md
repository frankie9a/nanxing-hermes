# Word 文档生成流水线（Markdown → 规范 .docx）

> 日期：2026-06-14 实战验证
> 场景：黄金+富氢水总体规划方案 V2.1 Word 交付

## 问题背景

pandoc 直接转换 markdown 到 docx 有严重局限：
- 复杂 markdown 表格被误识别为代码块
- ASCII 流程图保留为不可编辑的 Source Code 样式
- 段落样式混乱
- 缺乏企业交付所需的规范格式

## 推荐方案：python-docx 原生构建 + matplotlib 流程图

### 架构

```
Markdown 源文件
      │
      ▼
 Python 解析器（正则）
  ├─ 标题 → docx Heading
  ├─ 表格 → docx Table (Light Grid Accent 1)
  ├─ 代码块 → 判断是否含 ┌└├│ 等字符
  │   ├─ 是 → matplotlib 渲染为流程图 PNG → docx.add_picture()
  │   └─ 否 → 缩进 Consolas 段落
  └─ 段落 → 处理 **粗体** 内联格式
      │
      ▼
 页面设置 (A4边距) + 去AI味替换
      │
      ▼
  规范 .docx 交付
```

### 关键依赖

```bash
pip install python-docx matplotlib --break-system-packages
```

### 中文字体配置（必须）

matplotlib 默认 DejaVu Sans 无中文字形，使用 fc-list 查找系统字体：

```python
import matplotlib.font_manager as fm
for f in fm.fontManager.ttflist:
    if 'WenQuanYi' in f.name:  # 或 'SimHei', 'Noto Sans CJK' 等
        plt.rcParams['font.family'] = f.name
        break
plt.rcParams['axes.unicode_minus'] = False
```

### 流程图渲染

```python
from matplotlib.patches import FancyBboxPatch

# 节点：FancyBboxPatch 圆角矩形
box = FancyBboxPatch((x-1.3, y-0.5), 2.6, 1.0,
                     boxstyle="round,pad=0.1",
                     facecolor='#E8F0FE', edgecolor='#1A56DB', linewidth=1.5)

# 边：annotate 箭头
ax.annotate('', xy=(x2-1.3, y2), xytext=(x1+1.3, y1),
           arrowprops=dict(arrowstyle='->', color='#333333', lw=1.5))

# 保存高分辨率 PNG
plt.savefig(img_path, dpi=150, bbox_inches='tight', facecolor='white')
```

### 嵌入 Word

```python
doc.add_picture(img_path, width=Inches(6.0))
# 加居中图注
p = doc.add_paragraph()
p.alignment = WD_ALIGN_PARAGRAPH.CENTER
run = p.add_run('▲ 流程图')
run.font.size = Pt(8); run.italic = True
```

## 流程图的 ASCII 解析策略

从 ASCII 流程图中提取节点和边：

```python
# 节点：│ 文字 │ 中的内容
for m in re.finditer(r'│([^│]+)│', line):
    node = m.group(1).strip()

# 水平箭头：─+→ 模式
for arrow_match in re.finditer(r'─+→', line):
    # 找箭头左右的节点建立边关系
    # 有标签的边：提取箭头上的文字描述

# 无显式边时：按节点顺序自动生成线性流
```

## 行号污染陷阱

**症状**：用 `read_file` 返回的带行号内容（`1|`、`2|` 前缀）直接 `write_file`，pandoc 将其识别为代码块，整个文档只生成 2 个 Source Code 段落。

**修复**：写入前用正则去行号：
```python
text = re.sub(r'^\s*\d+\|', '', text, flags=re.MULTILINE)
```
或直接从源文件读取原始内容，不通过 read_file 工具。

## 反模式（禁止）

- ❌ **用 Word 表格模拟流程图**：这是"反人性"的做法，可读性不如 markdown ASCII 图。用户明确拒绝。
- ❌ **pandoc 直转复杂 markdown**：表格多、有流程图的文档不能用 pandoc。
- ❌ **不配置中文字体就渲染 matplotlib**：结果全是方块。

## 实战数据（黄金富氢水 V2.1）

| 指标 | 数值 |
|------|------|
| 源文件 | V2.md (78KB, 964 行) |
| 解析元素 | 41 标题 + 36 表格 + 12 代码块(10 流程图) + 86 段落 |
| 输出 | 226KB .docx, 185 段, 36 原生表格, 10 张流程图 PNG |
| 构建脚本 | ~200 行 Python |
| 执行时间 | <10 秒 |
| 流程图方案 | matplotlib FancyBboxPatch + FancyArrowPatch, 150dpi |
| 中文字体 | WenQuanYi Zen Hei |
