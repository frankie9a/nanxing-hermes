# no_agent Cron Script 容错模式

> 适用于 Hermes no_agent cron job 中网络依赖脚本的通用容错设计

## 重试模式

```python
import subprocess, time, sys

MAX_RETRIES = 3
RETRY_DELAY = 60

for attempt in range(1, MAX_RETRIES + 1):
    # 连通性预检
    ping = subprocess.run(
        ["ssh", "-o", "ConnectTimeout=5", host, "echo ok"],
        capture_output=True, text=True, timeout=10,
    )
    if ping.returncode != 0:
        if attempt < MAX_RETRIES:
            print(f"[RETRY {attempt}/{MAX_RETRIES}] {host} 不可达", file=sys.stderr)
            time.sleep(RETRY_DELAY)
            continue
        print(f"[FAIL] 不可达 (已重试{MAX_RETRIES}次)", file=sys.stderr)
        sys.exit(1)

    result = subprocess.run(scp_cmd, capture_output=True, text=True, timeout=60)
    if result.returncode == 0:
        print(f"成功" + (f" (第{attempt}次尝试)" if attempt > 1 else ""))
        break
    else:
        if attempt < MAX_RETRIES:
            time.sleep(RETRY_DELAY)
        else:
            print(f"[FAIL] 失败 (已重试{MAX_RETRIES}次)", file=sys.stderr)
            sys.exit(1)
```

## 关键设计要点

1. **SSH 预检 + SCP 分两步**：避免 SCP 超时等待，先快速检测连通性
2. **递增报告**：`[RETRY 1/3]` → `[RETRY 2/3]` → `[FAIL]`，日志可追踪
3. **成功时标注重试次数**：`(第2次尝试成功)` 帮助运维判断网络质量
4. **超时参数**：ConnectTimeout=5s（预检），timeout=60s（SCP）
5. **exit code 1**：失败时 sys.exit(1)，让 cron 正确标记 error 状态

## 参考实现

- `~/.hermes/scripts/nanxing-pam-export.py` — 南星→微光 PAM 同步（3次重试+60s间隔）
- `/root/.hermes/scripts/weiguang-pam-export.py` — 微光→南星 PAM 同步（同样模式）
