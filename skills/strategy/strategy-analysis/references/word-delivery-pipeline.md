# Markdown → 规范 Word 交付管线

> 日期：2026-06-14 实战验证（黄金富氢水案例，5轮迭代）
> 目标：将分析方案markdown转为可直接交付客户的规范Word文档

## 核心教训

**pandoc直转不可交付。** 必须用python-docx原生构建，关键在流程图处理。

## 迭代历史

| 版本 | 流程图方案 | 结果 | 根因 |
|------|----------|------|------|
| v1 pandoc | ASCII代码块 | ❌ 表格丢失、流程图不可读 | pandoc无法解析markdown表格(因行号污染) |
| v2 python-docx表格 | 表格模拟 | ❌ "反人类，无法接受" | 用户原话：流程图用表格表达完全不符合人类认知 |
| v3 matplotlib | 手绘流程图 | ❌ 中文乱码 | DejaVu Sans无CJK字形 |
| v4 matplotlib+中文字体 | 手绘流程图 | ❌ 比例失调、放大后不可读 | 手写坐标布局代码天然不如专业布局引擎 |
| **v5 Graphviz** | **dot布局引擎** | **✅** | 专业自动布局 + 200dpi + 文泉驿正黑 |

## 技术方案

### 工具链
```
markdown → python解析(章节/表格/代码块) → python-docx构建Word
                                         → 代码块中ASCII流程图 → Graphviz dot → PNG → 嵌入Word
```

### 依赖
```bash
sudo apt-get install graphviz       # dot布局引擎
pip install graphviz python-docx    # Python绑定
```

### 流程图渲染要点

1. **ASCII流程图自动转dot**：解析`│xxx│`为节点、`→`为边
2. **节点>15自动纵向布局**：`rankdir=TB`，避免横向过度拉伸
3. **中文字体**：`fontname="WenQuanYi Zen Hei"`
4. **长文本自动换行**：每8字插入`\n`
5. **DPI=200**：确保嵌入Word后文字清晰
6. **图片宽度自适应**：宽高比>8用6.5英寸，高度>1000px用5.5英寸

### 去AI味

在Word构建完成后，遍历段落和表格做词级替换（见`avoid-ai-writing-zh` skill）。

## 反模式

- ❌ pandoc直转 → 表格/流程图丢失
- ❌ 流程图用表格表达 → 反人类
- ❌ 手写matplotlib坐标 → 布局差、维护难
- ❌ 忽略中文字体配置 → 方块
- ❌ 所有图用统一宽度 → 扁长图被压缩

## 参考脚本

`/tmp/build_word_v5.py`（本session产物）包含完整实现：
- 章节/表格/代码块解析器
- ASCII→DOT转换器（含自动换行、布局选择）
- python-docx Word构建器
- 去AI味后处理器
