# 火山引擎 DeepSeek 过滤代理 — 最新完整代码（2026-05-31 双轮修复）

## 文件位置
`~/.codex/volc_proxy.py`（南星服务器当前部署版本）

## 完整代码（2026-05-31 双轮修复版）

```python
#!/usr/bin/env python3
"""火山引擎 DeepSeek 过滤代理 — 移除 Codex CLI 不兼容字段后转发"""
import http.server
import socketserver
import json
import urllib.request
import urllib.error
import traceback

class Proxy(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        content_len = int(self.headers.get('Content-Length', 0))
        body = self.rfile.read(content_len)

        try:
            data = json.loads(body)
            # 1. 移除 external_web_access / web_search_preview / namespace 工具
            # 注意：web_search 保留！火山引擎原生支持（需在控制台开通）
            if 'tools' in data:
                original = len(data['tools'])
                data['tools'] = [t for t in data['tools']
                                 if str(t.get('type','')).lower() not in
                                 ('external_web_access', 'web_search_preview', 'namespace')]
                if len(data['tools']) != original:
                    print(f"[proxy] Filtered tools: {original} -> {len(data['tools'])}", flush=True)
                # 1b. 清理工具内嵌的 external_web_access 字段
                # Codex CLI 的 web_search 工具结构: {"type":"web_search","external_web_access":false}
                # type 过滤无法捕获此内嵌字段，必须单独剥离
                for tool in data['tools']:
                    if isinstance(tool, dict) and 'external_web_access' in tool:
                        del tool['external_web_access']
                        print(f"[proxy] Stripped external_web_access from tool type={tool.get('type')}", flush=True)

            # 2. 移除火山引擎不支持的字段
            for key in ['client_metadata']:
                if key in data:
                    del data[key]
                    print(f"[proxy] Removed: {key}", flush=True)

            # 3. 火山引擎要求所有 input 项带 status 字段（不仅续接时）
            # 2026-05-31 修正：移除 previous_response_id 前置条件 → 首次请求也需要 status
            if isinstance(data.get('input'), list):
                for item in data['input']:
                    if isinstance(item, dict) and 'status' not in item:
                        item['status'] = 'completed'
                print(f"[proxy] Added status to {len(data['input'])} input items", flush=True)

            body = json.dumps(data).encode('utf-8')
        except Exception as e:
            print(f"[proxy] JSON parse error: {e}", flush=True)

        req = urllib.request.Request(
            f"https://ark.cn-beijing.volces.com/api/v3{self.path}",
            data=body,
            headers={k: v for k, v in self.headers.items()
                     if k.lower() not in ('host', 'content-length')},
            method='POST',
        )
        try:
            resp = urllib.request.urlopen(req, timeout=60)
            resp_body = resp.read()
            self.send_response(resp.status)
            for k, v in resp.headers.items():
                if k.lower() not in ('transfer-encoding', 'content-encoding'):
                    self.send_header(k, v)
            self.end_headers()
            self.wfile.write(resp_body)
        except urllib.error.HTTPError as e:
            err_body = e.read().decode('utf-8', errors='replace')[:500]
            print(f"[proxy] HTTP {e.code}: {err_body}", flush=True)
            self.send_response(e.code)
            self.end_headers()
            self.wfile.write(err_body.encode())
        except Exception as e:
            print(f"[proxy] Error: {e}", flush=True)
            self.send_response(502)
            self.end_headers()
            self.wfile.write(str(e).encode())

    def do_GET(self):
        req = urllib.request.Request(
            f"https://ark.cn-beijing.volces.com/api/v3{self.path}",
            headers={k: v for k, v in self.headers.items() if k.lower() != 'host'},
        )
        resp = urllib.request.urlopen(req)
        resp_body = resp.read()
        self.send_response(resp.status)
        for k, v in resp.headers.items():
            if k.lower() not in ('transfer-encoding', 'content-encoding'):
                self.send_header(k, v)
        self.end_headers()
        self.wfile.write(resp_body)

    def log_message(self, format, *args):
        print(f"[proxy] {self.address_string()} - {format % args}", flush=True)


if __name__ == '__main__':
    PORT = 8791
    socketserver.TCPServer.allow_reuse_address = True
    with socketserver.TCPServer(("127.0.0.1", PORT), Proxy) as httpd:
        print(f"[proxy] Started on 127.0.0.1:{PORT}", flush=True)
        httpd.serve_forever()
```

## 四项过滤/转换逻辑

| 步骤 | 处理内容 | 原因 |
|------|---------|------|
| 1 | 移除 `external_web_access`, `web_search_preview`, `namespace` 工具类型 | 火山引擎不支持这些工具类型 |
| 1b | 剥离 `web_search` 工具上的 `external_web_access` 内嵌字段 | Codex CLI 发送 `{"type":"web_search","external_web_access":false}`，type 过滤无法捕获内嵌字段 |
| 2 | 删除 `client_metadata` 字段 | 火山引擎不认识此字段 |
| 3 | 为 `input` 数组项无条件补 `"status": "completed"` | 火山引擎要求所有 input 项（首次+续接）都需此字段 |

## 关键发现历程

| 日期 | 发现 | 修复 |
|------|------|------|
| 2026-05-29 | `external_web_access` 工具类型不兼容 | 添加 type 过滤 |
| 2026-05-31 ① | `input.status` 首次请求也必需 | 移除 `previous_response_id` 前置条件 |
| 2026-05-31 ② | `external_web_access` 是内嵌字段不是类型 | 添加 Step 1b 字段剥离 |

## 关于 web_search 和 network_access

- ✅ `web_search` 工具类型**应保留**（火山引擎原生支持）
- ✅ `network_access = "enabled"` **可以工作**（配合上述修复）
- ⚠️ 火山引擎账户需在控制台开通 Web Search：https://console.volcengine.com/common-buy/CC_content_plugin
- 未开通时 Codex 会报 `ToolNotOpen`，但不会崩溃

## 启动方式

```bash
# 启动（后台，日志追加）
python3 ~/.codex/volc_proxy.py >> ~/.codex/volc_proxy.log 2>&1 &

# 停止
kill $(ss -tlnp | grep 8791 | grep -oP 'pid=\K\d+')

# 检查
ss -tlnp | grep 8791
```

## 已知限制

| 限制 | 影响 | 状态 |
|------|------|------|
| 火山引擎 reasoning 事件格式不兼容 | `ReasoningSummaryDelta without active item` 日志 | 不影响功能 |
| Web Search 需账户开通 | `ToolNotOpen` 错误 | 需在火山引擎控制台开通 |
| 端口 TIME_WAIT | 重启代理需等端口释放 | 已加 `allow_reuse_address` |
| 非流式代理 | 代理不支持 SSE 流式转发 | 火山引擎 Responses API 非流式下可用 |
