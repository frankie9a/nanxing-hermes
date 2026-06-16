---
name: md-to-feishu-drive
description: "Use when you need to convert a Markdown report/analysis to a Word document and upload it to Feishu (Lark) Drive for user review and editing."
version: 1.0.0
author: Hermes Agent
license: MIT
metadata:
  hermes:
    tags: [productivity, feishu, lark, document, upload, markdown, docx]
    related_skills: [docx-generation-markdown, lark-drive, lark-doc]
---

# Markdown to Feishu Drive Uploader

## Overview

This skill converts a Markdown file to a Word (.docx) document and uploads it directly to Feishu (Lark) Drive, enabling users to review, download, and edit the document within the Feishu client.

## When to Use

- You have generated a Markdown report/analysis that needs to be delivered to the user
- The user needs to review/edit the document in Feishu
- You need to archive deliverables to a shared Feishu folder
- **Do NOT use for:** simple text messages (use `send_message` instead), code files (use code blocks instead)

## Prerequisites

1. **lark-cli** installed and authenticated with `user` identity
2. **markdown-to-docx** npm package installed globally
3. The target folder token (obtainable via `lark-cli drive +create-folder`)

## Commands

### Upload to root folder

```bash
md_to_feishu_drive.sh <markdown-file> [target-name]
```

### Upload to specific folder (by folder_token)

```bash
md_to_feishu_drive.sh <markdown-file> [target-name] <folder_token>
```

### Get folder token

```bash
lark-cli drive +create-folder --name "Folder Name"
# Returns folder_token in the output
```

## Script Location

```
~/.hermes/scripts/md_to_feishu_drive.sh
```

## Workflow

1. Generate or write the Markdown content to a file
2. Run the script with the file path and optional target name
3. Script will:
   - Convert Markdown → DOCX using `markdown-to-docx`
   - Upload the DOCX to Feishu Drive via `lark-cli`
   - Return the file URL for user access

## Example

```bash
# Create a test report
cat > /tmp/report.md << 'EOF'
# Business Analysis Report

## Summary
Key findings from Q2 data.

## Metrics
| Metric | Value |
|--------|-------|
| Revenue | $1.2M |
| Growth | 15% |
EOF

# Upload to Feishu
~/.hermes/scripts/md_to_feishu_drive.sh /tmp/report.md "Q2_Business_Report" "I8FefPjijlhdsRdMf0kcx6xRnMc"
```

## Common Pitfalls

1. **lark-cli requires relative paths** — the script handles this by cd'ing to the working directory. Absolute paths like `/tmp/file.docx` may fail; use `./file.docx` from within the target directory.
2. **folder_token vs folder name** — folder_token (22-30 char alphanumeric) is more reliable than folder name search, which requires `search:docs:read` scope
3. **Font defaults to Korean** — `markdown-to-docx` uses "맑은 고딕" by default; this does not affect content readability
4. **PPTX import requires relative paths too** — `lark-cli drive +import --file ./file.pptx` works, but `--file /tmp/file.pptx` may fail with file-not-found
5. **Folder tokens may go stale** — if `lark-cli drive +upload --folder-token <token>` returns `parent node not exist (1061044)`, the token may be outdated or permissions changed. Fall back to root upload (omit `--folder-token`) and tell the user the file is in the drive root. They can move it manually in the Feishu client.
6. **`--as user` is required** for user-owned uploads; omitting it defaults to bot identity which may lack write permissions to the target folder
7. **Short folder tokens (8-9 chars) fail silently** — the script's folder_token regex is `^[A-Za-z0-9]{20,}$`. Tokens like `CoAvfp8C` (8 chars) or `HwK0fdgE` are too short, so the script treats them as folder names and tries `lark-cli drive +search`, which often returns empty. Result: file lands in **root folder** with no error. Always verify the token length before passing it. See `references/folder-token-resolution.md` for the correct resolution workflow.

## Folder Token Resolution

Short tokens stored in memory (e.g. the「南星交付中心」子目录 tokens) may be legacy node IDs rather than full drive folder_tokens. To resolve the actual folder_token:

```bash
# Step 1: Get root folder token
ROOT=$(lark-cli drive +inspect --help 2>&1 >/dev/null; lark-cli drive files --as user 2>&1 | python3 -c "
import sys,json
d=json.load(sys.stdin)
print(d['data']['folder_token'])
")

# Step 2: List children and find target folder
lark-cli drive files --folder-token "$ROOT" --as user | python3 -c "
import sys,json
d=json.load(sys.stdin)
for f in d.get('data',{}).get('files',[]):
    if '南星' in f.get('name',''):
        print(f['name'], f['token'])
"
```

If resolution fails, upload to root and tell the user the file location — they can move it manually in the Feishu client. This is the fallback documented in pitfall #5.

## PPTX to Feishu Slides (Advanced)

When the user needs a presentation (not just a Word doc), the same script can be adapted:

```bash
# 1. Generate PPTX from Markdown outline using python-pptx
python3 md_to_pptx.py outline.md output.pptx "Title"

# 2. Import to Feishu as Slides
cd /tmp && lark-cli drive +import --file ./output.pptx --name "Title" --type slides
```

This produces actual rendered slides with content, unlike XML-native creation which can produce blank pages if the XML structure is incorrect.

See `lark-slides` skill for full PPTX import details.

## Verification Checklist

- [ ] lark-cli auth status shows `user` identity as `ready`
- [ ] markdown-to-docx is installed (`npm install -g markdown-to-docx`)
- [ ] The target folder_token is valid
- [ ] The uploaded file appears in Feishu Drive
