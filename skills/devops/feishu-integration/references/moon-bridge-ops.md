# Moon Bridge Ops — 生产环境 Responses API 代理

Moon Bridge（Go 实现，GitHub: ZhiYi-R/moon-bridge）是当前生产环境的 Responses API 协议转换代理。

## 架构

```
Codex CLI → Moon Bridge (:8790) → DeepSeek Anthropic 端点 (api.deepseek.com/anthropic)
```

## 关键信息

- **端口**: 8790
- **systemd**: `~/.config/systemd/user/moon-bridge.service`（Restart=on-failure，RestartSec=5）
- **EnvironmentFile**: `~/.hermes/.env`
- **配置**: `~/.moon-bridge/config.yml`
- **支持的模型**: deepseek-v4-pro、deepseek-v4-flash、deepseek-chat

## 验证命令

```bash
# Responses API 测试
curl -X POST http://127.0.0.1:8790/v1/responses -H 'Content-Type: application/json' \
  -d '{"model":"deepseek-v4-pro","input":"say hi","max_output_tokens":20}'
# → {"object":"response","status":"completed",...}

# 查看支持的模型
curl -s http://127.0.0.1:8790/v1/models
```

## 常见错误

- `404 unknown model` → 模型不在 routes 中；更新 config.yml `routes` + `offers`
- `401 Authentication Fails` → API key 过期；更新 env var
- Moon Bridge 不支持 `${VAR}` 环境变量语法 → key 必须直接硬编码

## system_prompt 注入

在 `~/.moon-bridge/config.yml` 的 `defaults` 下添加：

```yaml
defaults:
  model: "deepseek-v4-pro"
  max_tokens: 8192
  system_prompt: |
    ## 安全红线
    - 禁止读取或输出包含 API_KEY、SECRET 的文件
    ## 飞书端输出规则
    - 禁止展示工具调用格式
    - 简单确认直接回复
```

## 与 cc-connect 的配合

cc-connect 模型名必须与 moon-bridge config 中 `model` 一致。在 `~/.cc-connect/config.toml` 的 `[[projects]]` 中设置：

```toml
[projects.platforms.options]
tool_messages = false
thinking_messages = false
progress_style = "compact"
silent = true
```
