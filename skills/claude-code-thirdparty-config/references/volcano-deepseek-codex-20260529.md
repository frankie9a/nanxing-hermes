# 火山引擎 DeepSeek + Codex CLI 验证记录（2026-05-29）

## 背景

探索 Codex CLI v0.130.0 接入火山引擎（字节跳动 Ark）DeepSeek 模型的可行性。

## 关键发现

火山引擎 DeepSeek 模型**支持 Responses API**（`/v3/responses` → 200），是国内首个验证支持 Responses API 的 DeepSeek 接入点。

但 Codex CLI v0.130.0 在 `responses` 模式下会**自动附加 `external_web_access` 工具**，火山引擎**不支持该工具字段**，直连返回 400。

## API 验证矩阵

| 端点 | 模型 | 结果 | 说明 |
|------|------|------|------|
| `GET /v3/models` | - | ✅ 200 | 返回模型列表，含 `deepseek-v4-flash-260425`、`deepseek-v4-pro-260425` |
| `POST /v3/chat/completions` | `deepseek-v4-flash-260425` | ✅ 200 | 正常返回，带 `reasoning_content` |
| `POST /v3/responses`（非流式） | `deepseek-v4-flash-260425` | ✅ 200 | **支持 Responses API** |
| `POST /v3/responses`（流式 SSE） | `deepseek-v4-flash-260425` | ✅ 200 | 流式正常，返回 `reasoning_summary_text.delta` |
| `POST /v3/responses`（Codex CLI 直连） | `deepseek-v4-flash-260425` | ❌ 400 | `external_web_access` / `web_search_preview` 工具不支持 |
| `POST /v3/responses`（过滤代理后） | `deepseek-v4-flash-260425` | ✅ 200 | **代理过滤后可用** |

### 字段兼容性细粒度矩阵（2026-05-30 实测）

| 字段/工具 | 火山引擎兼容 | 错误信息 |
|---|---|---|
| `tools[].type = "external_web_access"` | ❌ 400 | `unknown tool type: external_web_access` |
| `tools[].type = "web_search_preview"` | ❌ 400 | `unknown type: web_search_preview` |
| `client_metadata` | ❌ 400 | `json: unknown field "client_metadata"` |
| `store` | ✅ 200 | **支持，无需移除** |
| `prompt_cache_key` | ✅ 200 | **支持，无需移除** |

> **关键修正（2026-05-30）**：早期文档说代理需移除 `store` 和 `prompt_cache_key`，实测证明这两个字段火山引擎**完全支持**。代理只需过滤 `external_web_access` / `web_search_preview` 工具和 `client_metadata` 字段。

### 字段级兼容性明细（2026-05-30 实测更新）

| 字段/工具 | 是否支持 | Codex CLI 行为 | 代理处理 |
|-----------|---------|---------------|---------|
| `tools` 列表为空 `[]` | ✅ | 正常 | 无需处理 |
| `tools` 含 `external_web_access` | ❌ | **自动附加**，不可配置关闭 | **必须过滤移除** |
| `tools` 含 `web_search_preview` | ❌ | 部分版本发送 | **必须过滤移除** |
| `tools` 含 `namespace` | ❌ | v0.135.0 发送 | **必须过滤移除** |
| `client_metadata` | ❌ | 自动附加 | **必须过滤移除** |
| `store` | ✅ | 发送 | **无需过滤**（保留） |
| `prompt_cache_key` | ✅ | 发送 | **无需过滤**（保留） |

> **重要修正**：早期代理脚本过滤了 `store` 和 `prompt_cache_key`，实测这两个字段火山引擎**完全支持**，过滤它们是多余的。代理只需过滤 `tools` 中的不兼容工具和 `client_metadata`。

## 过滤代理方案

### 核心问题

Codex CLI 发送的请求体包含以下火山引擎不支持的字段：
1. `tools` 列表中的 `external_web_access` 和 `web_search_preview` 工具（Codex CLI 硬编码，无法关闭）
2. `client_metadata` 字段

> **注意**：`store` 和 `prompt_cache_key` 字段火山引擎**已支持**（2026-05-30 实测），无需过滤。

### 代理脚本

```python
import http.server, socketserver, json, urllib.request, traceback

class Proxy(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        content_len = int(self.headers.get('Content-Length', 0))
        body = self.rfile.read(content_len)
        
        try:
            data = json.loads(body)
            # 1. 移除 external_web_access / web_search_preview 工具
            if 'tools' in data:
                original_count = len(data['tools'])
                data['tools'] = [t for t in data['tools'] 
                               if str(t.get('type','')).lower() not in
                               ('external_web_access', 'web_search_preview', 'web_search')]
                print(f"Filtered tools: {original_count} -> {len(data['tools'])}", flush=True)
            
            # 2. 移除火山引擎不支持的字段（仅 client_metadata；store/prompt_cache_key 实测支持）
            for key in ['client_metadata']:
                if key in data:
                    del data[key]
                    print(f"Removed {key}", flush=True)
            
            body = json.dumps(data).encode('utf-8')
        except Exception as e:
            print(f"Error processing request: {e}", flush=True)
        
        # 3. 转发到火山引擎
        req = urllib.request.Request(
            f"https://ark.cn-beijing.volces.com/api/v3{self.path}",
            data=body,
            headers={k:v for k,v in self.headers.items() 
                    if k.lower() not in ('host', 'content-length')},
            method='POST'
        )
        try:
            resp = urllib.request.urlopen(req, timeout=30)
            resp_body = resp.read()
            print(f"Volc response: {resp.status}", flush=True)
            self.send_response(resp.status)
            for k,v in resp.headers.items():
                if k.lower() not in ('transfer-encoding', 'content-encoding'):
                    self.send_header(k, v)
            self.end_headers()
            self.wfile.write(resp_body)
        except urllib.error.HTTPError as e:
            print(f"HTTPError: {e.code} - {e.reason}", flush=True)
            print(f"Error body: {e.read().decode('utf-8', errors='replace')[:500]}", flush=True)
            self.send_response(e.code)
            self.end_headers()
            self.wfile.write(str(e).encode())
        except Exception as e:
            print(f"Error: {e}", flush=True)
            traceback.print_exc()
            self.send_response(502)
            self.end_headers()
            self.wfile.write(str(e).encode())
    
    def do_GET(self):
        req = urllib.request.Request(
            f"https://ark.cn-beijing.volces.com/api/v3{self.path}",
            headers={k:v for k,v in self.headers.items() if k.lower() != 'host'}
        )
        resp = urllib.request.urlopen(req)
        resp_body = resp.read()
        self.send_response(resp.status)
        for k,v in resp.headers.items():
            if k.lower() not in ('transfer-encoding', 'content-encoding'):
                self.send_header(k, v)
        self.end_headers()
        self.wfile.write(resp_body)

with socketserver.TCPServer(("127.0.0.1", 8791), Proxy) as httpd:
    print("Filter proxy on 127.0.0.1:8791", flush=True)
    httpd.serve_forever()
```

### 使用流程

```bash
# 1. 启动代理
python3 ~/.codex/volc_proxy.py > ~/.codex/volc_proxy.log 2>&1 &

# 2. 配置 Codex CLI（~/.codex/config.toml）
model_provider = "volc"
model = "deepseek-v4-flash-260425"
model_reasoning_effort = "medium"
network_access = "disabled"
disable_response_storage = true

[model_providers.volc]
name = "Volcano Engine"
base_url = "http://127.0.0.1:8791"
env_key = "ARK_API_KEY"
wire_api = "responses"
requires_openai_auth = true

# 3. 使用
export ARK_API_KEY="your-volcano-engine-key"
codex exec "写一个 Python 函数计算斐波那契数列"
```

## 已知限制

1. **Reasoning 日志报错**：火山引擎的 reasoning 事件格式与 Codex CLI 期望略有不同，会输出大量 `ReasoningSummaryDelta without active item` 和 `OutputTextDelta without active item` 错误日志，但**不影响最终输出**
2. **需要本地代理**：必须保持代理运行，增加了架构复杂度
3. **network_access 必须关闭**：火山引擎不支持 `external_web_access` 工具
4. **Codex CLI 硬编码行为**：即使配置 `network_access = "disabled"`，Codex CLI 仍然发送 `external_web_access` 工具参数，无法通过配置关闭

## 实际测试输出

```
$ codex exec "写一个 Python 函数计算斐波那契数列"

OpenAI Codex v0.130.0
--------
model: deepseek-v4-flash-260425
provider: volc
--------

由于当前环境是只读沙箱，无法执行命令或写文件，但我可以直接把代码写在回复里。

以下是计算斐波那契数列的 Python 函数：

def fibonacci(n):
    """返回斐波那契数列的前 n 项（列表形式）。"""
    if n <= 0:
        return []
    if n == 1:
        return [0]
    
    seq = [0, 1]
    for _ in range(2, n):
        seq.append(seq[-1] + seq[-2])
    return seq
```

## 相关验证

### 不带工具的 Responses API 请求（验证平台本身支持）

```bash
curl -s -X POST https://ark.cn-beijing.volces.com/api/v3/responses \
  -H "Authorization: Bearer $ARK_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "deepseek-v4-flash-260425",
    "input": "hi",
    "max_output_tokens": 50,
    "tools": []
  }'
# 返回：200，正常
```

### Codex CLI 直连失败（验证问题来源）

```bash
# Codex CLI 发送的请求包含 external_web_access 工具
# 火山引擎返回：
{"error":{"code":"InvalidParameter","message":"The parameter `tool` specified in the request are not valid: `json: unknown field \"external_web_access\"`"}}
```

## 结论

火山引擎 DeepSeek 是国内首个验证支持 Responses API 的 DeepSeek 接入点，通过本地过滤代理可成功接入 Codex CLI v0.130.0。这是目前唯一可行的 Codex CLI + DeepSeek 方案（截至 2026-05-30）。

### 2026-05-30 端到端验证更新

**已完整验证 Codex CLI v0.135.0 → 过滤代理(端口 8792) → 火山引擎 DeepSeek-v4-pro**：

- ✅ `codex exec "写一个 Python 函数计算斐波那契数列"` — 成功生成代码、写入文件、运行测试、全部通过
- ✅ Tokens: 62,697
- ⚠️ 日志噪音：`ReasoningSummaryDelta without active item`（不影响输出）
- ⚠️ `namespace` 工具类型也需过滤（v0.135.0 新增）

**当前过滤代理需拦截的工具类型**：`external_web_access`, `web_search_preview`, `web_search`, `namespace`

**Profile 配置文件必须包含**：
```toml
[projects."/home/agentuser/projects"]
trust_level = "trusted"
sandbox = "danger-full-access"
```
否则 codex exec 会因 git repo check 失败而拒绝执行。

**端口选择**：若 8791 被占用（残留进程），改用 8792 即可。`sudo fuser -k <port>/tcp` 可强制释放。
