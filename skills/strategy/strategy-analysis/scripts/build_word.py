#!/usr/bin/env python3
"""Markdown→规范Word构建器（含Graphviz流程图渲染）
用法: python3 build_word.py <input.md> <output.docx>
依赖: graphviz, python-docx, Pillow
"""
import re, os, sys
from docx import Document
from docx.shared import Pt, Cm, RGBColor, Inches
from docx.enum.text import WD_ALIGN_PARAGRAPH
import graphviz

def parse_markdown(text):
    """解析markdown为结构化元素列表 [(type, ...), ...]"""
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
                code_lines.append(lines[i]); i += 1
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
            para_lines.append(lines[i]); i += 1
        if para_lines: elements.append(('para', '\n'.join(para_lines)))
        else: i += 1
    return elements

def ascii_to_dot(lines):
    """ASCII流程图→Graphviz DOT"""
    text = '\n'.join(lines)
    if not re.search(r'[┌└├│┬┴─┐┘┤┼]', text):
        return None
    node_map = {}
    nodes = []
    edges = []
    for line in lines:
        for m in re.finditer(r'│([^│]+)│', line):
            nt = m.group(1).strip()
            if nt and nt not in node_map:
                sid = f'n{len(node_map)}'
                node_map[nt] = sid
                clean = re.sub(r'\s+', '', nt)
                label = '\\n'.join([clean[i:i+8] for i in range(0, len(clean), 8)]) if len(clean) > 8 else clean
                nodes.append((sid, label))
    for line in lines:
        for am in re.finditer(r'─+→', line):
            ap = am.start()
            before, after = line[:ap], line[ap+am.end()-am.start():]
            mb = list(re.finditer(r'│([^│]+)│', before))
            ma = list(re.finditer(r'│([^│]+)│', after))
            if mb and ma:
                lt, rt = mb[-1].group(1).strip(), ma[0].group(1).strip()
                if lt in node_map and rt in node_map:
                    lbl = line[ap:ap+am.end()-am.start()].strip('─→ ').strip()
                    edges.append((node_map[lt], node_map[rt], lbl))
    if not edges and len(nodes) >= 2:
        edges = [(nodes[j][0], nodes[j+1][0], '') for j in range(len(nodes)-1)]
    if not nodes: return None
    rd = 'TB' if len(nodes) > 15 else 'LR'
    dot = [f'digraph G {{', f'  rankdir={rd};', '  dpi=200;', '  bgcolor=white;',
           '  node [shape=box, style="rounded, filled", fillcolor="#E8F0FE",',
           '        fontname="WenQuanYi Zen Hei", fontsize=11, margin="0.15,0.1"];',
           '  edge [fontname="WenQuanYi Zen Hei", fontsize=9, color="#333333"];']
    for sid, label in nodes:
        dot.append(f'  {sid} [label="{label.replace(chr(34), chr(92)+chr(34))}"];')
    for src, dst, lbl in edges:
        dot.append(f'  {src} -> {dst}{f" [label=\\"{lbl}\\"]" if lbl else ""};')
    dot.append('}')
    return '\n'.join(dot)

def build_word(elements, out_path, img_dir='/tmp/flowcharts'):
    """构建规范Word文档"""
    os.makedirs(img_dir, exist_ok=True)
    doc = Document()
    for s in doc.sections:
        s.top_margin = Cm(2.54); s.bottom_margin = Cm(2.54)
        s.left_margin = Cm(3.18); s.right_margin = Cm(3.18)
    doc.styles['Normal'].font.size = Pt(10.5)
    doc.styles['Normal'].paragraph_format.line_spacing = 1.5
    
    img_n = [0]
    for et, *args in elements:
        if et == 'heading':
            lv, ti = args
            if lv == 1:
                p = doc.add_paragraph(); p.alignment = WD_ALIGN_PARAGRAPH.CENTER
                r = p.add_run(ti); r.font.size = Pt(22); r.bold = True
            elif lv == 2:
                p = doc.add_paragraph(); r = p.add_run(ti); r.font.size = Pt(15); r.bold = True
                p.paragraph_format.space_before = Pt(18)
            elif lv == 3:
                p = doc.add_paragraph(); r = p.add_run(ti); r.font.size = Pt(12); r.bold = True
                p.paragraph_format.space_before = Pt(12)
        elif et == 'table':
            rows = args[0]
            if not rows: continue
            t = doc.add_table(rows=len(rows), cols=max(len(r) for r in rows), style='Light Grid Accent 1')
            for ri, rd in enumerate(rows):
                for ci, ct in enumerate(rd):
                    if ci < len(t.rows[ri].cells):
                        c = t.cell(ri, ci); c.text = ''
                        r = c.paragraphs[0].add_run(ct); r.font.size = Pt(9)
                        if ri == 0: r.bold = True
            doc.add_paragraph()
        elif et == 'code':
            code = '\n'.join(args[0])
            if re.search(r'[┌└├│┬┴─┐┘┤┼]', code):
                dot_code = ascii_to_dot(args[0])
                if dot_code:
                    img_n[0] += 1
                    ip = f'{img_dir}/flow_{img_n[0]}'
                    try:
                        g = graphviz.Source(dot_code, format='png', engine='dot')
                        g.render(ip, cleanup=True)
                        if os.path.exists(ip + '.png'):
                            from PIL import Image
                            im = Image.open(ip + '.png')
                            w, h = im.size
                            r = w/h
                            wd = Inches(6.5) if r > 8 else Inches(5.5) if h > 1000 else Inches(6.0)
                            doc.add_picture(ip + '.png', width=wd)
                            doc.add_paragraph()
                    except Exception: pass
            else:
                p = doc.add_paragraph(); p.paragraph_format.left_indent = Cm(1)
                p.add_run(code).font.size = Pt(8)
        elif et == 'para':
            p = doc.add_paragraph()
            for part in re.split(r'(\*\*.*?\*\*)', args[0]):
                if part.startswith('**') and part.endswith('**'):
                    p.add_run(part[2:-2]).bold = True
                else:
                    p.add_run(part)
    doc.save(out_path)
    return doc

if __name__ == '__main__':
    if len(sys.argv) < 3:
        print("用法: python3 build_word.py <input.md> <output.docx>")
        sys.exit(1)
    with open(sys.argv[1]) as f:
        text = f.read()
    elements = parse_markdown(text)
    build_word(elements, sys.argv[2])
    print(f"完成: {os.path.getsize(sys.argv[2])} bytes")
