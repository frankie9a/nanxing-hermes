#!/usr/bin/env python3
"""Codex 飞书服务健康检查（volc_proxy + cc-connect + 火山引擎连通性）
Watchdog 模式: exit 0 = 静默, exit 1 = 告警
"""
import subprocess, sys, json, urllib.request, os

ARK_KEY = ""
env_path = os.path.expanduser("~/.config/systemd/user/cc-connect.service.d/env.conf")
try:
    with open(env_path) as f:
        for line in f:
            if "ARK_API_KEY=" in line:
                ARK_KEY = line.split("ARK_API_KEY=")[1].strip().strip('"')
                break
except:
    pass

checks = []

r = subprocess.run(["systemctl", "--user", "is-active", "volc-proxy"], capture_output=True, text=True)
checks.append(("volc-proxy", r.returncode == 0, r.stdout.strip()))

r = subprocess.run(["systemctl", "--user", "is-active", "cc-connect"], capture_output=True, text=True)
checks.append(("cc-connect", r.returncode == 0, r.stdout.strip()))

r = subprocess.run(["ss", "-tlnp"], capture_output=True, text=True)
checks.append(("port 8791", "8791" in r.stdout, "listening" if "8791" in r.stdout else "NOT listening"))

if ARK_KEY:
    try:
        req = urllib.request.Request(
            "http://127.0.0.1:8791/responses",
            data=json.dumps({
                "model": "deepseek-v4-pro-260425",
                "input": [{"type": "message", "role": "user", "content": [{"type": "input_text", "text": "OK"}]}],
                "max_output_tokens": 10
            }).encode(),
            headers={"Content-Type": "application/json", "Authorization": f"Bearer {ARK_KEY}"},
            method="POST"
        )
        resp = urllib.request.urlopen(req, timeout=20)
        body = json.loads(resp.read())
        if "output" in body:
            checks.append(("api", True, "OK"))
        elif "error" in body:
            err = body["error"]
            checks.append(("api", False, f"{err.get('code')}: {err.get('message','')[:80]}"))
    except Exception as e:
        checks.append(("api", False, str(e)[:100]))
else:
    checks.append(("api", False, "ARK_API_KEY not found"))

ok = all(c[1] for c in checks)
lines = []
for name, status, detail in checks:
    icon = "OK" if status else "FAIL"
    lines.append(f"{icon} {name}: {detail}")

print("\n".join(lines))
sys.exit(0 if ok else 1)
