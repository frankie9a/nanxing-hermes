# 文档交付工作流 — Markdown → Word → 飞书云盘

> 来源：2026-05-27 南星实践
> 适用：准生产环境分析报告自动化交付

---

## 完整闭环

```
服务器生成 Markdown 初稿
        ↓
  npm markdown-to-docx 转换为 Word 文档
        ↓
  lark-cli drive +upload 上传到飞书云盘指定目录
        ↓
  老唐在飞书客户端查阅/下载/编辑
        ↓
  文档拆分为 PPT 章节内容
        ↓
  lark-cli slides +create 生成汇报演讲 PPT
```

## 工具链

### 1. markdown-to-docx 转换

```bash
# 安装
npm install -g markdown-to-docx

# 基本用法
markdown-to-docx --input report.md --output report.docx

# 指定字体（中文场景推荐）
markdown-to-docx --input report.md --output report.docx --font "微软雅黑"
```

**注意**：默认字体为 "验为黑体" (Malgun Gothic)，中文文档建议通过 `--font` 参数指定中文字体。

### 2. lark-cli 云盘上传

```bash
# 创建目录并获取 folder_token
lark-cli drive +create-folder --name "南星报告"
# 返回: folder_token = "I8FefPjijlhdsRdMf0kcx6xRnMc"

# 上传到根目录
cd /tmp
lark-cli drive +upload --file ./report.docx --name "report.docx"

# 上传到指定目录
cd /tmp
lark-cli drive +upload --file ./report.docx --name "report.docx" \
  --folder-token "I8FefPjijlhdsRdMf0kcx6xRnMc"
```

## 关键约束

### 相对路径强制

`lark-cli drive +upload --file` 必须是当前目录下的相对路径，不支持绝对路径。

**错误**：
```bash
lark-cli drive +upload --file /tmp/report.docx --name "report.docx"
# → cannot read file: stat /tmp/report.docx: no such file or directory
```

**正确**：
```bash
cd /tmp
lark-cli drive +upload --file ./report.docx --name "report.docx"
```

### auth qrcode 相对路径

`lark-cli auth qrcode -o` 也必须是相对路径，不能用 `/tmp/xxx.png`。

**正确**：
```bash
cd /tmp
lark-cli auth qrcode "<url>" -o lark_auth.png
```

## 自动化脚本

位置：`~/.hermes/scripts/md_to_feishu_drive.sh`

用法：
```bash
# 上传到根目录
md_to_feishu_drive.sh report.md "业务分析报告"

# 上传到指定文件夹（使用 folder_token）
md_to_feishu_drive.sh report.md "业务分析报告" "I8FefPjijlhdsRdMf0kcx6xRnMc"
```

功能：
- Markdown → DOCX 转换
- 自动上传到飞书云盘
- 支持指定目标文件夹
- 支持文件名自定义
