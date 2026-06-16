# 飞书集成能力边界 — 文档交付与云盘上传

## 当前已有能力

| 工具名 | 功能 | 状态 |
|--------|------|------|
| `send_message` | 发送文字/图片到飞书聊天框 | ✅ 正常 |
| `feishu_doc_read` | 读取飞书文档内容 | ✅ 正常 |
| `feishu_drive_list_comments` | 列出文档评论 | ✅ 正常 |
| `feishu_drive_reply_comment` | 回复文档评论 | ✅ 正常 |
| `feishu_drive_add_comment` | 添加文档评论 | ✅ 正常 |

## 当前缺失能力

| 工具名 | 功能 | 状态 | 阻止原因 |
|--------|------|------|-----------|
| `feishu_drive_upload` | 上传文件到云盘 | ❌ 缺失 | 需要封装 API |
| `feishu_docx_create` | 创建新文档 | ❌ 缺失 | 需要封装 API |
| `feishu_docx_write` | 向文档写入内容 | ❌ 缺失 | 需要封装 API |

## 飞书开放平台 API 支持情况

### 云盘文件上传

**API 端点**：`POST /open-apis/drive/v1/files/upload_all`（小文件）或 `upload_prepare` + `upload_part` + `upload_finish`（分片上传）

**SDK 支持**：`lark_oapi` 已安装，可使用 `BaseRequest` 模式调用

**Key 参数**：
- `file_name`: 文件名
- `parent_type`: `explorer`
- `parent_node`: 文件夹 token（如果不传则上传到"我的空间"根目录）
- `file`: 文件内容

**响应**：返回 `file_token`，可用于后续操作

### 创建文档

**API 端点**：`POST /open-apis/docx/v1/documents`

**Key 参数**：
- `title`: 文档标题
- `folder_token`: 目标文件夹 token（可选）

**响应**：返回 `document_id`（即 doc_token）

### 写入文档内容

**API 端点**：`POST /open-apis/docx/v1/documents/:document_id/blocks`

**Key 参数**：
- `document_id`: 文档 token
- `block_id`: 目标位置 block（通常是页面根 block）
- `children`: 要插入的 block 数组
- `index`: 插入位置索引

**限制**：飞书没有直接的"Markdown 一键渲染"接口。需要将 Markdown 解析为对应的 Block JSON 结构（paragraph, heading, code, bullet 等）后再调用 API。

### 发送文件消息

**API 端点**：`POST /open-apis/im/v1/messages?receive_id_type=chat_id`

**msg_type**: `file`

**Key 参数**：
- `receive_id`: chat_id
- `msg_type`: `file`
- `content`: `{"file_key": "<FILE_KEY>"}`

**注意**：`file_key` 来自 IM 文件上传（步骤 3），而非 Drive 上传的 `file_token`。两者不同。

## 所需权限 Scope

在飞书开放平台（open.feishu.cn）应用后台申请以下权限：

| 权限 Scope | 用途 | 优先级 |
|-----------|------|--------|
| `drive:file` | 上传文件到云盘 | **高** |
| `docx:document` | 创建和编辑文档 | **高** |
| `sheets:spreadsheet` | 创建和编辑表格 | 中 |
| `slides:slide` | 创建和编辑幻灯片 | 低 |

**申请后还需要**：企业管理员在飞书管理后台审批通过，这些权限才能生效。

## 实现路径

### 短期（立即可用）

1. 本地生成 Markdown/文件
2. 通过飞书聊天框以文字/代码块形式发送

### 中期（需权限申请）

1. 封装 `feishu_drive_upload` 工具 → 上传本地文件到云盘
2. 封装 `feishu_docx_create` + `feishu_docx_write` 工具 → 创建文档并写入内容
3. 封装 `feishu_send_file_message` 工具 → 发送文件消息到指定聊天

### 长期（可选）

1. 支持 Markdown 自动转换为飞书 Block 结构
2. 支持表格/幻灯片创建
3. 支持指定目录上传

## 参考资料

- 飞书开放平台文档：https://open.feishu.cn/document/server-docs/docs/drive-v1/upload/upload_all
- Docx API：https://open.feishu.cn/document/server-docs/docs/docx-v1/document/create
- Block 写入 API：https://open.feishu.cn/document/server-docs/docs/docx-v1/block/create
