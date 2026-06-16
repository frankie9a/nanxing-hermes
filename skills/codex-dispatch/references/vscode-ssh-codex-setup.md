# VS Code Remote SSH Codex CLI 配置修复

> 收录日期：2026-06-08 | 适用版本：Codex CLI v0.135.0 + Moon Bridge

## 症状

VS Code Remote SSH 终端中运行 Codex CLI：
```
⚠ Model metadata for `deepseek-chat` not found. Defaulting to fallback metadata.
■ Missing environment variable: `DEEPSEEK_API_KEY`.
```

## 根因

VS Code SSH 会话的 shell 环境不会加载 crontab/systemd 的环境变量。两个问题：

1. **`env_key = "DEEPSEEK_API_KEY"`**：Codex CLI 检查这个环境变量是否存在。VS Code SSH shell 中未设置 → 报错。
2. **`models_catalog.json` 缺失**：Codex CLI v0.135 需要此文件来获取模型能力元数据。

## 修复

### 1. 环境变量

将 `env_key` 改为一个始终存在的系统变量（如 `HOME`），因为 Moon Bridge 不验证 API key：

```toml
# ~/.codex/config.toml
[model_providers.deepseek]
env_key = "HOME"           # ← 从 DEEPSEEK_API_KEY 改为 HOME
```

> **不要设为空字符串 `""`** — Codex CLI 会尝试读取空变量名，报 "Missing environment variable: ``"

### 2. models_catalog.json

Moon Bridge 可自动生成：

```bash
/usr/local/bin/moon-bridge \
  -print-codex-config deepseek-chat \
  -config /home/agentuser/.moon-bridge/config.yml \
  -codex-base-url "http://127.0.0.1:8790/v1" \
  -codex-home /home/agentuser/.codex
```

这会在 `~/.codex/models_catalog.json` 写入完整的模型元数据。

### 3. 重载 VS Code

修改后必须 `Cmd+Shift+P` → `Developer: Reload Window`，或在 Codex 终端 `/new` 重开会话。
