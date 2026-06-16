# 文档交付基础设施建设参考

## Markdown → Word 转换工具

使用 `markdown-to-docx` npm 包进行转换：

```bash
# 安装（如未安装）
npm install -g markdown-to-docx

# 使用
markdown-to-docx --input report.md --output report.docx
# 或
markdown-to-docx --input report.md --output report.docx --font "微软雅黑"
```

**注意**：`markdown-to-docx` 默认使用 "Malgun Gothic" 字体。中文场景可通过 `--font` 参数指定中文字体。

## 云盘上传关键约束（Pitfall）

`lark-cli drive +upload --file` 必须传入**当前目录下的相对路径**，不支持绝对路径（如 `/tmp/file.txt`）。

**错误示例**：
```bash
lark-cli drive +upload --file /tmp/report.docx --name "report.docx"
# 报错: cannot read file: stat /tmp/report.docx: no such file or directory
```

**正确做法**：
```bash
cd /tmp
lark-cli drive +upload --file ./report.docx --name "report.docx"
```

如需指定目标文件夹，使用 `folder_token`：

```bash
# 创建文件夹并获取 token
lark-cli drive +create-folder --name "南星报告"
# 返回: folder_token = "I8FefPjijlhdsRdMf0kcx6xRnMc"

# 上传到指定文件夹
cd /tmp
lark-cli drive +upload --file ./report.docx --name "report.docx" --folder-token "I8FefPjijlhdsRdMf0kcx6xRnMc"
```

## 完整闭环工作流

```
服务器生成 Markdown 初稿
        ↓
  markdown-to-docx 转换为 Word 文档（可选 — 也可直接用 lark-cli drive +import）
        ↓
  lark-cli drive +upload 上传到飞书云盘指定目录
        ↓
  老唐在飞书客户端查阅/下载/编辑
        ↓
  文档拆分为 PPT 章节内容
        ↓
  lark-cli slides +create 生成汇报演讲 PPT
```

## 自动化脚本

封装好的脚本位于 `scripts/md_to_feishu_drive.sh`，支持：

```bash
# 上传到根目录
md_to_feishu_drive.sh report.md "业务分析报告"

# 上传到指定文件夹（使用 folder_token）
md_to_feishu_drive.sh report.md "业务分析报告" "I8FefPjijlhdsRdMf0kcx6xRnMc"
```
