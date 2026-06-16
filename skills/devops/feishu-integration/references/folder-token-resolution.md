# Folder Token Resolution — 飞书云盘子目录 token 解析

## 问题背景

memory 中存储的「南星交付中心」子目录 token（如 `CoAvfp8C`、`HwK0fdgE`）只有 8-9 个字符，而 `md_to_feishu_drive.sh` 的 folder_token 识别正则要求 `[A-Za-z0-9]{20,}`（至少 20 位）。短 token 被当作文件夹名称处理，触发 `lark-cli drive +search`，但该命令通常返回空（权限或 scope 问题），导致文件静默上传到云盘根目录。

## Token 格式说明

飞书云盘的 folder_token（node token）标准长度是 20-30 个字符，例如：
- `YHpSfZyq4lhg5YdO4aOcBgNBnuH`（27 字符）— 南星交付中心根目录
- `I8FefPjijlhdsRdMf0kcx6xRnMc`（27 字符）— 示例

8-9 字符的短 token 可能是：
- 知识库（Wiki）的 node token（非云盘 token）
- 被截断存储的 token
- 其他飞书产品线的 ID

## 正确解析流程

### 方案 1：从根目录逐层遍历（最可靠）

```bash
# 获取根目录的 folder_token（通常是用户根目录）
ROOT=$(lark-cli drive files --as user 2>&1 | python3 -c "
import sys, re, json
text = sys.stdin.read()
# 尝试从输出中提取 folder_token
m = re.search(r'\"folder_token\"\s*:\s*\"([^\"]+)\"', text)
if m: print(m.group(1))
")

# 列出根目录下所有文件夹，找到「南星交付中心」
lark-cli drive files --folder-token "$ROOT" --as user 2>&1 | python3 -c "
import sys, json
d = json.load(sys.stdin)
for f in d.get('data',{}).get('files',[]):
    name = f.get('name','')
    token = f.get('token','')
    if '南星' in name:
        print(f'FOUND: {name} | token={token} (len={len(token)})')
"

# 继续遍历子目录...
```

### 方案 2：用 lark-cli drive +inspect（如果支持 token 参数）

```bash
lark-cli drive +inspect --help  # 先看当前版本支持的 flag 名称
```

不同版本的 `lark-cli` 可能用 `--file-token`、`--token`、或位置参数。

### 方案 3：Web 端手动获取（最直接）

1. 打开飞书客户端 → 云盘
2. 进入目标文件夹
3. 从 URL 中提取 token：`https://xxx.feishu.cn/drive/folder/<token>`

## 失败降级策略

当以上所有方案都失败时（如搜索无权限、API 变更、token 过期）：
- 上传到根目录（省略 `--folder-token`）
- 告知用户文件在根目录，可手动移动
- 这是 pitfall #5 的已知模式，不是异常

## 历史记录

- 2026-06-09：`CoAvfp8C`（8 字符）和 `HwK0fdgE`（8 字符）作为 folder_token 传入脚本，被误识别为文件夹名称，`+search` 返回空，两份文档上传到根目录。
- 脚本 regex 位置：`md_to_feishu_drive.sh` 第 70 行 `[[ "$FOLDER_PARAM" =~ ^[A-Za-z0-9]{20,}$ ]]`
