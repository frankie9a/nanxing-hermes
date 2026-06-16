# 远程服务器 Codex CLI + Moon Bridge 部署（DeepSeek 后端）

## 适用场景

目标服务器无法充值 OpenAI API 余额（无海外信用卡），改用 DeepSeek API 通过 Moon Bridge 转接。

## 架构

```
Codex CLI (v0.139) → Moon Bridge (:8790) → DeepSeek API (api.deepseek.com/anthropic)
```

## 部署步骤

### 1. 安装 Codex CLI

```bash
ssh root@TARGET "apt install -y npm && npm install -g @openai/codex@0.139.0"
```

### 2. 传输 Moon Bridge 二进制（gzip + SSH 管道，避 SCP 超时）

```bash
gzip -c /usr/local/bin/moon-bridge > /tmp/moon-bridge.gz
cat /tmp/moon-bridge.gz | ssh root@TARGET \
  "gunzip > /usr/local/bin/moon-bridge && chmod +x /usr/local/bin/moon-bridge"
```

### 3. 同步 Moon Bridge 配置（含 API key）

⚠️ **关键**：使用 `execute_code` 读取源配置 + yaml 解析提取完整 key，**严禁凭记忆手打**。

```python
# execute_code 读取源配置
import yaml
with open('/home/agentuser/.moon-bridge/config.yml') as f:
    src = yaml.safe_load(f)
# ... 构建目标配置，保持 api_key 完整 ...
```

通过 SSH 管道写入：`cat /tmp/config.yml | ssh root@TARGET 'cat > /root/.moon-bridge/config.yml'`

### 4. 配置 Codex CLI（v0.139 兼容）

```toml
# ~/.codex/config.toml
model_provider = "deepseek"
model = "deepseek-v4-pro"
model_reasoning_effort = "medium"
network_access = "enabled"
disable_response_storage = true

[model_providers.deepseek]
name = "DeepSeek (Moon Bridge)"
base_url = "http://127.0.0.1:8790/v1"
wire_api = "responses"     # ⚠️ v0.139 必须用 "responses"，不能用 "chat"
api_key = "noop"           # ⚠️ 本地代理用 "noop"，不能用 env_key = "NONE"
```

### 5. 启动服务

```bash
# 启动 Moon Bridge
ssh root@TARGET 'nohup /usr/local/bin/moon-bridge -config /root/.moon-bridge/config.yml > /var/log/moon-bridge.log 2>&1 &'

# 配置 crontab 守护
ssh root@TARGET '(crontab -l 2>/dev/null; echo "*/2 * * * * /root/.hermes/scripts/moon-bridge-watchdog.sh > /dev/null 2>&1") | crontab -'
```

### 6. 端到端验证

```bash
# 验证 Moon Bridge
ssh root@TARGET 'curl -s http://127.0.0.1:8790/v1/responses -X POST \
  -H "Content-Type: application/json" \
  -d "{\"model\":\"deepseek-v4-pro\",\"input\":\"回复一个字：好\",\"max_output_tokens\":10}"'

# 验证 Codex CLI
ssh root@TARGET 'cd /root && git init . 2>/dev/null; echo "回复一个字：好" | codex exec'
# 期望输出：好
```

## 常见问题

### ReasoningSummaryDelta without active item

Moon Bridge 返回的 reasoning summary 事件顺序与 Codex v0.139 预期不完全匹配，日志中会出现大量 `ERROR codex_core::util: ReasoningSummaryDelta without active item`。**不影响最终输出**，属兼容性噪音。

### SSH 命令引号问题

远程 SSH 命令优先用**单引号**包裹，避免双引号内 shell 特殊字符（`$`、反引号）被本地 bash 解析。
