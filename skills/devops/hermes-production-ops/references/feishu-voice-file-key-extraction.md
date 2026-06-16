# 飞书语音消息 file_key 提取

## 问题

`lark-cli im +chat-messages-list` 和 `+messages-mget` 对 `audio` 类型消息只返回 `[Voice: Xs]`，**不含 `body.content` JSON，无法获取 `file_key`**。

## 解决方案

直接调飞书 REST API 获取单条消息详情：

```python
# Step 1: tenant_access_token
POST https://open.feishu.cn/open-apis/auth/v3/tenant_access_token/internal
Body: {"app_id": "...", "app_secret": "..."}

# Step 2: 获取消息
GET https://open.feishu.cn/open-apis/im/v1/messages/{msg_id}
Authorization: Bearer <token>

# Step 3: 提取
items = data["data"]["items"]
inner = json.loads(items[0]["body"]["content"])
file_key = inner["file_key"]  # "file_v3_0012m_..."
duration = inner["duration"]  # 7000 (ms)
```

## 下载

```bash
lark-cli im +messages-resources-download \
  --message-id <om_xxx> --file-key <file_v3_xxx> \
  --type file --output ./voice.ogg
```

## Cron 环境注意

- `FEISHU_APP_SECRET` 环境变量必须显式注入 cron wrapper（cron 不 source .bashrc）
- `lark-cli` 路径需在 `PATH` 中（通常在 `~/.npm-global/bin/`）
- 写入 wrapper 示例：
  ```bash
  export PATH="/home/agentuser/.npm-global/bin:...:$PATH"
  export FEISHU_APP_SECRET="xxx"
  ```
