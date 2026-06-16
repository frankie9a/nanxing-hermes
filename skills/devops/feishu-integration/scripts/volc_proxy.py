#!/usr/bin/env python3
"""火山引擎 DeepSeek 过滤代理 — 移除 Codex CLI 不兼容字段后转发
systemd 管理 | 多线程 | 精简日志
"""
import http.server
import socketserver
import json
import urllib.request
import urllib.error
import os

DEBUG = os.environ.get('VOLC_PROXY_DEBUG', '0') == '1'
PORT = int(os.environ.get('VOLC_PROXY_PORT', '8791'))


class Proxy(http.server.BaseHTTPRequestHandler):

    def do_POST(self):
        content_len = int(self.headers.get('Content-Length', 0))
        body = self.rfile.read(content_len)

        try:
            data = json.loads(body)

            # 1. 移除不支持的工具类型
            if 'tools' in data:
                data['tools'] = [t for t in data['tools']
                                 if str(t.get('type', '')).lower()
                                 not in ('external_web_access', 'web_search_preview', 'namespace')]
                for tool in data['tools']:
                    if isinstance(tool, dict) and 'external_web_access' in tool:
                        del tool['external_web_access']

            # 2. 移除火山引擎不支持的字段
            data.pop('client_metadata', None)

            # 3. 无条件补 status（火山 /v3/responses 要求所有 list input）
            if isinstance(data.get('input'), list):
                for item in data['input']:
                    if isinstance(item, dict) and 'status' not in item:
                        item['status'] = 'completed'

            body = json.dumps(data).encode('utf-8')
            if DEBUG:
                print(f"[proxy] POST {self.path} — {len(body)} bytes", flush=True)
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
        resp = urllib.request.urlopen(req, timeout=30)
        resp_body = resp.read()
        self.send_response(resp.status)
        for k, v in resp.headers.items():
            if k.lower() not in ('transfer-encoding', 'content-encoding'):
                self.send_header(k, v)
        self.end_headers()
        self.wfile.write(resp_body)

    def log_message(self, format, *args):
        if DEBUG:
            print(f"[proxy] {self.address_string()} - {format % args}", flush=True)


class ThreadedServer(socketserver.ThreadingMixIn, socketserver.TCPServer):
    allow_reuse_address = True
    daemon_threads = True


if __name__ == '__main__':
    with ThreadedServer(("127.0.0.1", PORT), Proxy) as httpd:
        print(f"[proxy] Started on 127.0.0.1:{PORT} (threaded, debug={DEBUG})", flush=True)
        httpd.serve_forever()
