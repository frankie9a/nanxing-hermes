#!/usr/bin/env python3
"""Hermes Gateway 稳定性日常巡检 — 无异常则静默（exit 0）"""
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
    provider = model.get("provider", "?")
    default_model = model.get("default", "?")
    if provider != "deepseek-pro" or default_model != "deepseek-v4-pro":
        errors.append(f"模型配置异常: provider={provider}, model={default_model}")
    fallbacks = cfg.get("fallback_providers", [])
    if not fallbacks:
        errors.append("fallback_providers 为空")
except Exception as e:
    errors.append(f"配置读取失败: {e}")

# 4. 旧版本残留
hermes_dir = os.path.expanduser("~/.hermes")
for d in os.listdir(hermes_dir):
    full = os.path.join(hermes_dir, d)
    if d.startswith("hermes-agent-v") and d != "hermes-agent-v0.14.0" and os.path.isdir(full):
        errors.append(f"旧版本残留: {d}")

if errors:
    ts = subprocess.run(["date", "+%Y-%m-%d %H:%M:%S"], capture_output=True, text=True).stdout.strip()
    print(f"[{ts}] ⚠️ 网关异常:")
    for e in errors:
        print(f"  ❌ {e}")
    sys.exit(1)
else:
    sys.exit(0)
