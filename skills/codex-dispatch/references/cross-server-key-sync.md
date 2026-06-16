# 跨服务器 API Key 同步：安全复制方法

## 问题

配置文件中 API key 被工具截断显示（如 `sk-3ca...162b`），凭记忆手打到另一台服务器时中间字符容易出错，导致认证失败。

## 安全方法：execute_code 读取 + 管道写入

### Step 1：在源服务器用 execute_code 提取完整 key

```python
import yaml
from hermes_tools import terminal, write_file

# 读取源配置
with open('/home/agentuser/.moon-bridge/config.yml') as f:
    config = yaml.safe_load(f)

key = config['providers']['deepseek']['api_key']
print(f"Key: {key[:10]}...{key[-4:]} (len={len(key)})")

# 生成目标配置文件（含完整 key）
# ... 构建配置 dict ...

# 写入临时文件
with open('/tmp/target-config.yml', 'w') as f:
    yaml.dump(new_config, f, default_flow_style=False, allow_unicode=True)
```

### Step 2：通过 SSH 管道传输到目标服务器

```bash
cat /tmp/target-config.yml | ssh root@TARGET_IP 'cat > /root/.moon-bridge/config.yml'
```

### Step 3：重启目标服务并验证

```bash
ssh root@TARGET_IP 'pkill moon-bridge; sleep 1; nohup /usr/local/bin/moon-bridge -config /root/.moon-bridge/config.yml > /var/log/moon-bridge.log 2>&1 &'
ssh root@TARGET_IP 'curl -s http://127.0.0.1:8790/v1/responses -X POST -H "Content-Type: application/json" -d "{\"model\":\"deepseek-v4-pro\",\"input\":\"test\",\"max_output_tokens\":5}"'
```

## 反面案例（2026-06-10）

微光 Moon Bridge 配置中写入 `sk-3cab59bb1879465ead14caa7e2a9162b`（凭记忆手打），南星实际 key 为 `sk-3caec6f...162b`。中间字符不同，前后缀相同，导致微光 401 `invalid api key`。

## 关键原则

- **永远从源文件读取**，不要凭截断显示（`sk-3ca...162b`）手打
- **使用 yaml 解析**提取 key，保持完整长度
- **通过管道传输**，避免中间手工复制粘贴
- **传输后立即验证**认证是否通过
