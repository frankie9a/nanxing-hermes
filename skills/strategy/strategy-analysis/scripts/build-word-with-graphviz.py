#!/usr/bin/env python3
"""从 Markdown 构建规范 Word 文档 — Graphviz 流程图渲染方案

用法：修改 V2_PATH / OUT_PATH 后直接运行
依赖：apt install graphviz && pip install python-docx graphviz Pillow
"""
import re, os
from docx import Document
from docx.shared import Pt, Cm, RGBColor, Inches
from docx.enum.text import WD_ALIGN_PARAGRAPH
import graphviz

# ===== 配置 =====
V2_PATH = '/path/to/source.md'
OUT_PATH = '/path/to/output.docx'
IMG_DIR = '/tmp/flowcharts'
# ================

os.makedirs(IMG_DIR, exist_ok=True)
for f in os.listdir(IMG_DIR):
    os.remove(os.path.join(IMG_DIR, f))

# === 解析 Markdown ===
with open(V2_PATH, 'r') as f:
    text = f.read()
text = re.sub(r'^\s*\d+\|', '', text, flags=re.MULTILINE)

elements = []
lines = text.split('\n')
i = 0
while i < len(lines):
    line = lines[i]
    m = re.match(r'^(#{1,3})\s+(.+)$', line)
    if m:
        elements.append(('heading', len(m.group(1)), m.group(2).strip()))
        i += 1; continue
    if line.strip().startswith('|') and not re.match(r'^\|[\s\-:|]+\|$', line.strip()):
        table_rows = []
        while i < len(lines) and lines[i].strip().startswith('|'):
            row_line = lines[i].strip()
            if not re.match(r'^\|[\s\-:|]+\|$', row_line):
                cells = [c.strip() for c in row_line.split('|')[1:-1]]
                if cells: table_rows.append(cells)
            i += 1
        if table_rows: elements.append(('table', table_rows))
        continue
    if line.strip().startswith('```'):
        code_lines = []
        i += 1
        while i < len(lines) and not lines[i].strip().startswith('```'):
            code_lines.append(lines[i])
            i += 1
        i += 1
        if code_lines: elements.append(('code', code_lines))
        continue
    if line.strip().startswith('---'):
        i += 1; continue
    if not line.strip():
        i += 1; continue
    para_lines = []
    while i < len(lines) and lines[i].strip() and \
          not lines[i].strip().startswith('#') and \
          not lines[i].strip().startswith('|') and \
          not lines[i].strip().startswith('```') and \
          not lines[i].strip().startswith('---'):
        para_lines.append(lines[i])
        i += 1
    if para_lines: elements.append(('para', '\n'.join(para_lines)))
    else: i += 1


# === ASCII → Graphviz DOT ===
img_counter = [0]

def ascii_to_dot(lines):
    text = '\n'.join(lines)
    has_box = bool(re.search(r'[┌└├│┬┴─┐┘┤┼]', text))
    if not has_box:
        return None, 0

    nodes = []; edges = []; node_map = {}

    for line in lines:
        for m in re.finditer(r'│([^│]+)│', line):
            node_text = m.group(1).strip()
            if node_text and node_text not in node_map:
                short_id = f'n{len(node_map)}'
                node_map[node_text] = short_id
                clean = re.sub(r'\s+', '', node_text)
                if len(clean) > 8:
                    chunks = [clean[i:i+8] for i in range(0, len(clean), 8)]
                    label = '\\n'.join(chunks)
                else:
                    label = clean
                nodes.append((short_id, label))

    for line in lines:
        for arrow_match in re.finditer(r'─+→', line):
            arrow_pos = arrow_match.start()
            before = line[:arrow_pos]
            after = line[arrow_pos + arrow_match.end() - arrow_match.start():]
            m_before = list(re.finditer(r'│([^│]+)│', before))
            m_after = list(re.finditer(r'│([^│]+)│', after))
            if m_before and m_after:
                left_text = m_before[-1].group(1).strip()
                right_text = m_after[0].group(1).strip()
                if left_text in node_map and right_text in node_map:
                    label = line[arrow_pos:arrow_pos + arrow_match.end() - arrow_match.start()].strip('─→ ').strip()
                    edges.append((node_map[left_text], node_map[right_text], label or ''))

    if not edges and len(nodes) >= 2:
        for j in range(len(nodes) - 1):
            edges.append((nodes[j][0], nodes[j+1][0], ''))

    if not nodes:
        return None, 0

    n_nodes = len(nodes)
    rankdir = 'TB' if n_nodes > 12 else 'LR'

    if n_nodes > 20:
        dpi_val, fontsize, nodesep, ranksep = 300, 9, '0.15', '0.2'
    elif n_nodes > 12:
        dpi_val, fontsize, nodesep, ranksep = 250, 10, '0.25', '0.3'
    else:
        dpi_val, fontsize, nodesep, ranksep = 200, 11, '0.3', '0.4'

    dot = ['digraph G {',
           f'  rankdir={rankdir};',
           f'  dpi={dpi_val};',
           '  bgcolor=white;',
           f'  node [shape=box, style="rounded, filled", fillcolor="#E8F0FE",',
           f'        fontname="WenQuanYi Zen Hei", fontsize={fontsize}, margin="0.06,0.04"];',
           '  edge [fontname="WenQuanYi Zen Hei", fontsize=8, color="#333333"];',
           f'  nodesep={nodesep}; ranksep={ranksep};']

    for sid, label in nodes:
        dot.append(f'  {sid} [label="{label}"];')
    for src, dst, label in edges:
        lbl = f' [label="{label}"]' if label else ''
        dot.append(f'  {src} -> {dst}{lbl};')

    dot.append('}')
    return '\n'.join(dot), dpi_val


def render_flowchart(lines):
    text = '\n'.join(lines)
    if not re.search(r'[┌└├│┬┴─┐┘┤┼]', text):
        return None, 0

    dot_code, dpi_val = ascii_to_dot(lines)
    if not dot_code:
        return None, 0

    img_counter[0] += 1
    img_path = f'{IMG_DIR}/flow_{img_counter[0]}'

    try:
        g = graphviz.Source(dot_code, format='png', engine='dot')
        g.render(img_path, cleanup=True)
        png_path = img_path + '.png'
        if os.path.exists(png_path):
            return png_path, dpi_val
    except Exception as e:
        print(f"  Graphviz 失败: {e}")

    return None, 0


# === 构建 Word ===
doc = Document()
for section in doc.sections:
    section.top_margin = Cm(2.54)
    section.bottom_margin = Cm(2.54)
    section.left_margin = Cm(3.18)
    section.right_margin = Cm(3.18)

style = doc.styles['Normal']
style.font.size = Pt(10.5)
style.paragraph_format.line_spacing = 1.5
style.paragraph_format.space_after = Pt(6)


def add_para(doc, text):
    p = doc.add_paragraph()
    for part in re.split(r'(\*\*.*?\*\*)', text):
        if part.startswith('**') and part.endswith('**'):
            run = p.add_run(part[2:-2]); run.bold = True
        else:
            p.add_run(part)


def add_table(doc, rows):
    if not rows: return
    max_cols = max(len(r) for r in rows)
    table = doc.add_table(rows=len(rows), cols=max_cols, style='Light Grid Accent 1')
    for r_idx, row_data in enumerate(rows):
        for c_idx, cell_text in enumerate(row_data):
            if c_idx < max_cols:
                cell = table.cell(r_idx, c_idx)
                run = cell.paragraphs[0].add_run(cell_text)
                run.font.size = Pt(9)
                if r_idx == 0: run.bold = True
    doc.add_paragraph()


def add_code_block(doc, lines):
    text = '\n'.join(lines)
    has_box = bool(re.search(r'[┌└├│┬┴─┐┘┤┼]', text))
    if has_box:
        img_path, dpi_val = render_flowchart(lines)
        if img_path:
            from PIL import Image
            im = Image.open(img_path)
            w, h = im.size
            iw, ih = w / dpi_val, h / dpi_val
            MAX_H, MAX_W = 7.0, 6.0
            if ih > MAX_H:
                s = MAX_H / ih; iw, ih = iw * s, MAX_H
            elif iw > MAX_W:
                s = MAX_W / iw; iw, ih = MAX_W, ih * s
            doc.add_picture(img_path, width=Inches(iw))
            doc.add_paragraph()
        else:
            p = doc.add_paragraph(); p.paragraph_format.left_indent = Cm(1); p.add_run(text)
    else:
        p = doc.add_paragraph(); p.paragraph_format.left_indent = Cm(1)
        run = p.add_run(text); run.font.name = 'Consolas'; run.font.size = Pt(8)


# === 渲染 ===
for elem_type, *args in elements:
    if elem_type == 'heading':
        level, title = args
        if level == 1:
            p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.CENTER
            run = p.add_run(title); run.font.size = Pt(22); run.bold = True
            run.font.color.rgb = RGBColor(0x1A, 0x1A, 0x1A)
        elif level == 2:
            p = doc.add_paragraph()
            run = p.add_run(title); run.font.size = Pt(15); run.bold = True
            run.font.color.rgb = RGBColor(0x1A, 0x1A, 0x1A)
            p.paragraph_format.space_before = Pt(18)
        elif level == 3:
            p = doc.add_paragraph()
            run = p.add_run(title); run.font.size = Pt(12); run.bold = True
            run.font.color.rgb = RGBColor(0x33, 0x33, 0x33)
            p.paragraph_format.space_before = Pt(12)
    elif elem_type == 'table':
        add_table(doc, args[0])
    elif elem_type == 'code':
        add_code_block(doc, args[0])
    elif elem_type == 'para':
        add_para(doc, args[0])

doc.save(OUT_PATH)

# === 去 AI 味（词级替换） ===
doc2 = Document(OUT_PATH)
reps = [('商业闭环','商业完整链路'),('业务落地','业务执行'),
        ('沉淀经验','积累经验'),('经验沉淀','经验积累'),
        ('里程碑','关键节点'),('产业红利','产业回报'),
        ('商业生态','商业体系'),('产业生态','产业体系'),
        ('穿透监管','深入监管'),('库存水位','库存水平'),
        ('安全水位','安全水平'),('赋能','支撑'),
        ('抓手','切入点'),('关系矩阵','关系对照表')]
for p in doc2.paragraphs:
    for old, new in reps:
        for run in p.runs:
            if old in run.text: run.text = run.text.replace(old, new)
for t in doc2.tables:
    for row in t.rows:
        for cell in row.cells:
            for p in cell.paragraphs:
                for old, new in reps:
                    for run in p.runs:
                        if old in run.text: run.text = run.text.replace(old, new)
for p in doc2.paragraphs:
    for run in p.runs:
        if 'V2.0' in run.text: run.text = run.text.replace('V2.0', 'V2.1 (去AI味优化)')
doc2.save(OUT_PATH)
print(f"完成: {os.path.getsize(OUT_PATH)} bytes")
