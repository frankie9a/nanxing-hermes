# Codex CLI + 火山引擎代理配置指南 (v2)

> **场景**：Codex CLI 通过火山引擎（Volc）调用 DeepSeek 模型，需要解决 API 格式不兼容问题。
> **代理版本**：v2（2026-06-08）— 完整 Responses API → Chat Completions API 翻译。
> **适配 CLI 版本**：v0.135.0 ~ v0.137.0。

## 代理演进历史

| 版本 | CLI 适配 | 实现方式 | 已知问题 |
|------|----------|----------|----------|
| **v1** (初版) | v0.135.0 | 透明透传，Authorization header 替换 | CLI 升级 v0.137 后 `input.status` 缺失 |
| **v2** (当前) | v0.135.0 ~ v0.137.0 | 完整 Responses→Chat 翻译 + role 映射 | 稳定 |

### v2 新增功能
1. **路径重定向**：`/v1/responses` → `/v3/chat/completions`（不再透传）
2. **请求体翻译**：`input` 数组 → `messages` 数组，`instructions` → system message
3. **角色映射**：`developer` → `system`（火山引擎不支持 developer 角色）
4. **工具清洗**：过滤 `external_web_access`、`web_search`、`file_search` 等不支持类型
5. **字段剥离**：移除 `client_metadata`、`reasoning`、`previous_response_id` 等

## 配置结构

```
~/.codex/config.toml          # Codex CLI 主配置
~/.codex/volc_proxy.py        # 火山引擎代理 v2
/etc/systemd/system/volc_proxy.service  # systemd 服务（推荐）
```

## 1. Codex CLI 配置 (`~/.codex/config.toml`)

```toml
model_provider = "volc"
model = "deepseek-v4-pro-260425"  # 必须是火山引擎支持的模型 ID
model_reasoning_effort = "medium"
network_access = "enabled"
disable_response_storage = true

[model_providers.volc]
name = "Volcano Engine"
base_url = "http://127.0.0.1:8791"  # 指向本地 volc_proxy
env_key = "ARK_API_KEY"
wire_api = "responses"
requires_openai_auth = true

[models_metadata]
"deepseek-v4-pro-260425" = { context_window = 128000, max_output_tokens = 32768 }
"deepseek-v4-flash-260425" = { context_window = 128000, max_output_tokens = 32768 }
```

**关键字段说明**：
- `model`：必须是火山引擎有效的模型 ID（如 `deepseek-v4-pro-260425`）
- `base_url`：指向本地 volc_proxy（端口 8791）
- `wire_api`：固定为 `"responses"`（Codex CLI 只支持此模式）

## 2. 查询火山引擎支持的模型

```bash
curl -s https://ark.cn-beijing.volces.com/api/v3/models \
  -H "Authorization: Bearer $ARK_API_KEY" | \
  python3 -c "import sys,json; [print(f\"{m['id']} - {m.get('status','unknown')}\") for m in json.load(sys.stdin)['data'] if 'deepseek' in m['id'].lower() or 'doubao' in m['id'].lower()]"
```

## 3. volc_proxy.py v2 核心逻辑

**路径映射**：
```python
mapping = {
    '/v1/responses': '/chat/completions',  # v2: 直接路由到 chat/completions
    '/responses': '/chat/completions',
    '/v1/chat/completions': '/chat/completions',
}
```

**请求翻译入口**（`do_POST` 中触发条件）：
```python
if target_path == '/chat/completions' and 'input' in data and 'messages' not in data:
    data = self._translate_responses_to_chat(data)
```

**核心转换** `_translate_responses_to_chat()`：
```python
def _translate_responses_to_chat(self, data):
    """OpenAI Responses API → Chat Completions API"""
    messages = []
    raw_input = data.pop('input', [])
    instructions = data.pop('instructions', None)

    # input 数组 → messages 数组
    for item in raw_input:
        role = item.get('role', 'user')
        # 角色映射（火山引擎仅支持 system/user/assistant/tool）
        if role == 'developer':
            role = 'system'
        elif role not in ('system', 'user', 'assistant', 'tool'):
            role = 'user'
        content = item.get('content', '')
        # 内容展平（处理 content 数组格式）
        if isinstance(content, list):
            text_parts = [p.get('text','') for p in content
                         if isinstance(p,dict) and p.get('type')=='input_text']
            content = '\n'.join(text_parts) if text_parts else str(content)
        messages.append({'role': role, 'content': content})

    if instructions:
        messages.insert(0, {'role': 'system', 'content': instructions})
    data['messages'] = messages

    # 工具清洗
    if 'tools' in data:
        clean = [t for t in data['tools']
                 if t.get('type','').lower() not in
                 ('external_web_access','web_search_preview','namespace','web_search','file_search')]
        data['tools'] = clean if clean else None

    # 剥离不支持字段
    for key in ['client_metadata','metadata','reasoning','previous_response_id',
                 'truncation','include','user','parallel_tool_calls','status']:
        data.pop(key, None)
    return data
```

**⚠️ 必须同时移除旧版工具过滤代码**（v1 的 `_translate_responses_to_chat` 已内置清洗，do_POST 中的旧 `if 'tools' in data:` 代码块需删除，否则缩进冲突）。

## 4. systemd 服务配置

```ini
[Unit]
Description=Volcano Engine Proxy for Codex CLI
After=network.target

[Service]
Type=simple
User=agentuser
ExecStart=/usr/bin/python3 /home/agentuser/.codex/volc_proxy.py
Restart=always
RestartSec=5
Environment=VOLC_PROXY_PORT=8791

[Install]
WantedBy=multi-user.target
```

**管理命令**：
```bash
sudo systemctl daemon-reload
sudo systemctl enable volc_proxy.service
sudo systemctl start volc_proxy.service
sudo systemctl status volc_proxy.service
```

## 5. 常见错误

### 错误 1：404 Not Found

**症状**：`The model or endpoint deepseek-v4-pro does not exist`
**根因**：模型名不匹配火山引擎实际 ID
**修复**：使用 `deepseek-v4-pro-260425`（含后缀），或查询可用模型列表

### 错误 2：MissingParameter: input.status

**症状**（v0.137.0 专属）：
```
{"error":{"code":"MissingParameter","message":"missing `input.status` parameter"}}
```
**根因**：volc_proxy 仍为 v1 透明透传模式，Codex CLI v0.137 新增字段未被翻译
**修复**：升级 volc_proxy 到 v2（添加 `_translate_responses_to_chat` 方法，路由到 `/chat/completions`）

### 错误 3：InvalidParameter: invalid role `developer`

**症状**（v0.137.0 + v2 代理）：
```
{"error":{"code":"InvalidParameter","message":"invalid value: developer, supported values are: system, assistant, user, tool"}}
```
**根因**：Codex CLI v0.137 发送 `role: developer` 消息，火山引擎不支持
**修复**：在 `_translate_responses_to_chat` 中添加 `if role == 'developer': role = 'system'` 映射

### 错误 4：端口占用

**修复**：`fuser -k 8791/tcp && sleep 1 && restart`（注意 kill 命令可能误杀 shell，用 `fuser` 更安全）

## 6. 验证流程

```bash
# 1. 检查 volc_proxy 是否运行
ps aux | grep volc_proxy | grep -v grep

# 2. 检查端口
ss -tlnp | grep 8791

# 3. 测试直接 API 调用
curl -s http://127.0.0.1:8791/v1/responses \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $ARK_API_KEY" \
  -d '{
    "model": "deepseek-v4-pro-260425",
    "input": [{"role": "user", "content": "Say hello"}],
    "max_tokens": 50
  }'

# 4. 测试 Codex CLI
codex exec --skip-git-repo-check -m deepseek-v4-pro-260425 << 'EOF'
Say hello
EOF
```

## 7. 相关文件

- `~/.codex/config.toml` — Codex CLI 主配置
- `~/.codex/volc_proxy.py` — 火山引擎代理（需自定义实现）
- `/etc/systemd/system/volc_proxy.service` — systemd 服务
- `~/.hermes/config.yaml` — Hermes 配置（独立，不冲突）
