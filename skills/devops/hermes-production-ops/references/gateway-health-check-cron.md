# Gateway 稳定性日常巡检脚本

用于 cron 定时任务，检查 Hermes Gateway 四项健康指标：

1. systemd 状态（`is-active`）
2. 网关进程数（必须是 1）
3. 主模型配置（deepseek-v4-pro）
4. 旧版本残留

**行为**：健康时 exit 0（静默），异常时 exit 1 + stdout 输出错误信息。

## 部署为 cron

```bash
hermes cron create \
  --name "Gateway稳定性巡检" \
  --schedule "0 9 * * *" \
  --script gateway-health-check.py \
  --no-agent \
  --prompt "执行网关健康检查脚本。异常时报告，健康时静默。"
```

## 脚本

存储于 `~/.hermes/scripts/gateway-health-check.py`：

```python
#!/usr/bin/env python3
"""Hermes Gateway 稳定性日常巡检 — 无异常则静默"""
import subprocess, sys, yaml, os

errors = []

# 1. systemd 状态
try:
    active = subprocess.run(
        ["systemctl", "--user", "is-active", "hermes-gateway.service"],
        capture_output=True, text=True, timeout=10
    ).stdout.strip()
    if active != "active":
        errors.append(f"systemd状态: {active}")
except Exception as e:
    errors.append(f"systemd检查失败: {e}")

# 2. 进程检查：只有一个 gateway 实例
try:
    procs = subprocess.run(
        ["pgrep", "-f", "hermes_cli.main gateway"],
        capture_output=True, text=True, timeout=10
    ).stdout.strip().split()
    if len(procs) != 1:
        errors.append(f"gateway进程数异常: {len(procs)} (期望1)")
except Exception as e:
    errors.append(f"进程检查失败: {e}")

# 3. 配置检查：主模型
try:
    with open(os.path.expanduser("~/.hermes/config.yaml")) as f:
        cfg = yaml.safe_load(f)
    model = cfg.get("model", {})
    if model.get("provider") != "deepseek-pro" or model.get("default") != "deepseek-v4-pro":
        errors.append(f"模型配置异常: provider={model.get('provider')}, model={model.get('default')}")
    if not cfg.get("fallback_providers"):
        errors.append("fallback_providers 为空")
except Exception as e:
    errors.append(f"配置读取失败: {e}")

# 4. 旧版本残留检查
hermes_dir = os.path.expanduser("~/.hermes")
for d in os.listdir(hermes_dir):
    if d.startswith("hermes-agent-v") and d != "hermes-agent-v0.14.0":
        full = os.path.join(hermes_dir, d)
        if os.path.isdir(full):
            errors.append(f"旧版本残留: {d}")

if errors:
    print(f"[{subprocess.run(['date', '+%Y-%m-%d %H:%M:%S'], capture_output=True, text=True).stdout.strip()}] ⚠️ 网关异常:")
    for e in errors:
        print(f"  ❌ {e}")
    sys.exit(1)
else:
    sys.exit(0)
```
