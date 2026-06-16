# Fallback Provider 配置参考（微光服务器）

> 本文档记录 2026-05-27 微光服务器 fallback 配置错误的排查过程、根因和修复方案。

---

## 错误现象

用户报错：
```
Sorry, I encountered an error (RuntimeError).
No LLM provider configured. Run to select a provider, or run for first-time configuration.
```

## 排查过程

### Step 1：查看 config.yaml

```bash
ssh root@101.32.247.135 "cat /root/.hermes/config.yaml | grep -A5 'fallback'"
```

输出：
```yaml
fallback_providers:          # ❌ 错误键名
  - provider: bailian
    model: qwen-plus
```

底部注释明确写的是 `fallback_model:`（单数对象格式），不是 `fallback_providers:`（列表格式）。

### Step 2：查环境变量

```bash
ssh root@101.32.247.135 "env | grep -iE 'bailian|qwen|api_key'"
# 结果：空
```

`providers.bailian.api_key_env` 指向 `BAILIAN_API_KEY`，但系统环境里没有这个变量。

## 根因汇总

| 问题 | 根因 | 修复 |
|:---|:---|:---|
| `No LLM provider configured` | `fallback_providers` 不是有效配置键 | 改为 `fallback_model` |
| 同上 | `BAILIAN_API_KEY` 环境变量未设置 | 设置并持久化 |

## 正确配置示例

```yaml
model:
  default: MiniMax-M2.7
  provider: minimax-cn

providers:
  minimax-cn:
    base_url: https://api.minimax.chat/v1
    api_key_env: MINIMAX_CN_API_KEY
  bailian:
    base_url: https://dashscope.aliyuncs.com/compatible-mode/v1
    api_key_env: BAILIAN_API_KEY

# 正确的 fallback 配置（对象格式）
fallback_model:
  provider: bailian
  model: qwen-plus
```

## 自动修复脚本（SSH 不稳定场景）

微光服务器（新加坡）SSH 经常超时，不适合交互式修复。使用以下后台重试脚本：

```bash
#!/bin/bash
HOST="root@101.32.247.135"
MAX_RETRIES=60
DELAY=15

for i in $(seq 1 $MAX_RETRIES); do
    echo "[$i/$MAX_RETRIES] Trying SSH to weiguang..."
    
    if ssh -o ConnectTimeout=10 -o StrictHostKeyChecking=no "$HOST" "echo 'CONNECTED'" 2>/dev/null | grep -q "CONNECTED"; then
        echo "SSH connected! Starting fix..."
        
        # 1. Backup
        ssh "$HOST" "cp /root/.hermes/config.yaml /root/.hermes/config.yaml.bak.$(date +%Y%m%d_%H%M%S)"
        
        # 2. Fix fallback_providers -> fallback_model
        ssh "$HOST" "python3 << 'PYEOF'
import re
with open('/root/.hermes/config.yaml', 'r') as f:
    content = f.read()

old_block = r'fallback_providers:\s*\n\s+-\s+provider:\s+bailian\s*\n\s+model:\s+qwen-plus'
new_block = 'fallback_model:\n  provider: bailian\n  model: qwen-plus'
content_new = re.sub(old_block, new_block, content)

if content_new == content:
    content_new = content.replace('fallback_providers:', 'fallback_model:')
    content_new = re.sub(r'(fallback_model:\s*\n)\s+-\s+provider:', r'\1  provider:', content_new)

with open('/root/.hermes/config.yaml', 'w') as f:
    f.write(content_new)
print('Config updated.')
PYEOF
"
        
        # 3. Verify
        ssh "$HOST" "grep -A3 'fallback_model' /root/.hermes/config.yaml | head -5"
        ssh "$HOST" "python3 -c \"import yaml; yaml.safe_load(open('/root/.hermes/config.yaml')); print('YAML VALID')\""
        
        # 4. Restart
        ssh "$HOST" "pkill -9 -f hermes 2>/dev/null; sleep 2; nohup hermes gateway > /var/log/hermes.log 2>&1 &"
        
        # 5. Check status
        sleep 3
        ssh "$HOST" "ps aux | grep hermes | grep -v grep | head -3"
        
        echo "=== FIX COMPLETE ==="
        exit 0
    fi
    
    sleep $DELAY
done

echo "FAILED after $MAX_RETRIES retries"
exit 1
```

## 环境变量设置模板

```bash
# 设置（替换 sk-xxx 为实际 Key）
export BAILIAN_API_KEY="sk-xxx"

# 持久化
echo 'export BAILIAN_API_KEY="sk-xxx"' >> /root/.bashrc

# 验证
echo $BAILIAN_API_KEY
```

## 老唐的 Fallback 链规则

| 层级 | Provider | Model | 说明 |
|------|----------|-------|------|
| 主力 | minimax-cn | MiniMax-M2.7 | 默认调用 |
| Fallback | bailian | qwen-plus | MiniMax 不可用时 |
| 排除 | zai (GLM) | — | **不进入 fallback** |

## 深度陷阱：配置被反复覆盖

### 现象

修复后正常进入 fallback，但随后 agent（或其他操作）又把 `fallback_model` 改回了 `fallback_providers`，甚至引入了错误的 `dashscope` provider：

```yaml
# 错误状态示例
fallback_providers:        # ← 又被改回列表格式
  - model: qwen-plus      # ← 参数位置也错了
    provider: dashscope    # ← 错误的 provider 名称
```

### 根因

1. **Agent "自作主张"修改配置**：当用户要求"优化 fallback 触发频率"时，agent 可能会重新生成配置，误用旧格式或添加不存在的 provider
2. **Provider 名称混淆**：`dashscope` 是平台名，但在 Hermes v0.14 配置中应使用 `bailian` 作为 provider 标识
3. **Python yaml.dump 破坏格式**：使用 `yaml.dump()` 重写整个 config 时，可能会丢失注释、改变键顺序，甚至意外删除其他 provider 定义（如 `minimax-cn`）

### 防御性修复策略

**原则**：尽量用 `sed`/`re.sub` 做最小化修改，避免整体重写 config。

```python
# 安全修复脚本（最小化修改）
import re

with open('/root/.hermes/config.yaml', 'r') as f:
    content = f.read()

# 1. 删除错误的 fallback_providers 块
content = re.sub(r'^fallback_providers:\s*\n(?:\s+-\s+.*\n)*', '', content, flags=re.M)

# 2. 删除错误的 dashscope provider
content = re.sub(r'^\s+dashscope:\s*\n(?:\s+.*\n)*', '', content, flags=re.M)

# 3. 添加/恢复 fallback_model（如果不存在）
if 'fallback_model:' not in content:
    content = re.sub(
        r'^(model:\s*\n(?:\s+.*\n)+)',
        r'\1\nfallback_model:\n  provider: bailian\n  model: qwen-plus\n',
        content,
        flags=re.M
    )

# 4. 确保 bailian provider 正确
target = '''  bailian:
    base_url: https://dashscope.aliyuncs.com/compatible-mode/v1
    api_key_env: BAILIAN_API_KEY
'''
if 'bailian:' not in content:
    content = re.sub(r'^(providers:\s*\n)', r'\1' + target, content, flags=re.M)

with open('/root/.hermes/config.yaml', 'w') as f:
    f.write(content)
```

## API Key Redaction Trap（跨服务器操作致命陷阱）

### 现象

从本地服务器（南星）读取 `BAILIAN_API_KEY` 时，系统返回：
```bash
env | grep BAILIAN
# BAILIAN_API_KEY=***
```

然后使用这个 `***` 值写入远程服务器（微光）的 `config.yaml`：
```yaml
providers:
  bailian:
    api_key: "***"  # ❌ 写入的是字面量 "***"，不是真实 key
```

或硬编码一个假 key：
```yaml
    api_key: "sk-9faf8a9c9a5f4c8e9a7d8e6f5a4b3c2d"  # ❌ 假 key
```

**结果**：curl 测试远程服务器 key 时返回 200（因为 curl 读的是 `.env` 里的真实 key），但 Gateway 读的是 `config.yaml` 里的假 key → 401。

### 根因

- 系统安全机制对 `env` 输出中的 API Key 做 redaction，显示为 `***`
- Python `os.environ.get()` 返回的也可能是 redacted 值
- 跨服务器 SSH 操作时，如果本地没有真实 key，就无法安全地传给远程

### 防御策略

**原则**：跨服务器配置时，绝不从 `env` 或 `os.environ` 读取 key 写入远程 config。

**正确做法**：

1. **从源文件读取 key**（绕过 redaction）：
```bash
# 从 .env 文件直接读取（不经过 env redaction）
KEY=$(grep '^BAILIAN_API_KEY=' /root/.hermes/.env | cut -d= -f2-)
```

2. **在目标服务器本地执行**（推荐）：
```bash
# 在微光服务器上执行，读取本地的 .env 并写入 config
KEY=$(grep '^BAILIAN_API_KEY=' /root/.hermes/.env | cut -d= -f2-)
sed -i "s|api_key_env: BAILIAN_API_KEY|api_key: $KEY|" /root/.hermes/config.yaml
```

3. **验证写入的 key 不是 `***`**：
```bash
python3 -c "
import yaml
d = yaml.safe_load(open('/root/.hermes/config.yaml'))
key = d.get('providers', {}).get('bailian', {}).get('api_key', '')
assert key != '***', 'API key was redacted!'
assert len(key) > 20, 'API key looks suspiciously short'
print('Key length OK:', len(key))
"
```

### 诊断：curl 200 但 Gateway 401

这是 API key redaction trap 的典型症状：
```bash
# curl 用 .env 里的 key → 200
curl -H "Authorization: Bearer $(grep '^BAILIAN_API_KEY=' .env | cut -d= -f2)" ...
# → 200 ✅

# Gateway 用 config.yaml 里的 key → 401
# 因为 config.yaml 里的 key 是 *** 或假 key
```

**确认方法**：
```bash
# 检查 config 里实际写入的 key
grep -A2 'bailian:' /root/.hermes/config.yaml | grep api_key
# 如果看到 api_key: "***" 或明显假的 key → 确认中招
```

---

## 环境变量 vs 直接 api_key

### 问题场景

微光使用 `hermes-restarter.py`（非 systemd）管理 Gateway。`api_key_env: BAILIAN_API_KEY` 依赖的环境变量可能在 restarter 子进程中未继承。

**检查方法**：
```bash
# 检查 Gateway 进程实际环境
cat /proc/$(pgrep -f 'hermes.*gateway')/environ | tr '\0' '\n' | grep BAILIAN
# 如果为空，说明 env 未传入
```

### 解决方案

| 方案 | 适用场景 | 安全性 |
|------|---------|--------|
| `api_key_env` + `.env` 文件 | systemd 管理，有 `EnvironmentFile=` | 较好 |
| `api_key_env` + 手动 export | 前台启动 | 一般 |
| **直接 `api_key`** | restarter 环境、调试 | 较低（key 写入文件） |

**应急做法**（当环境变量无法传入时）：
```python
# 从 .env 读取 key 直接写入 config（应急）
import re

with open('/root/.hermes/.env', 'r') as f:
    env = f.read()

key = [l.split('=', 1)[1].strip() for l in env.split('\n') if l.startswith('BAILIAN_API_KEY=')][0]

with open('/root/.hermes/config.yaml', 'r') as f:
    content = f.read()

content = re.sub(
    r'(bailian:\s*\n)(\s+base_url:.*?\n)(\s+)api_key_env: BAILIAN_API_KEY',
    r'\1\2\3api_key: ' + key,
    content
)

with open('/root/.hermes/config.yaml', 'w') as f:
    f.write(content)
```

> ⚠️ **安全提醒**：直接写 `api_key` 到 config.yaml 会使 key 暴露在文件系统中。修复后应恢复为 `api_key_env` 模式，并排查环境变量继承问题。

## Config 修改后必须重启 Gateway 才能加载新 api_key

### 现象

修改 `config.yaml` 将 `api_key_env: BAILIAN_API_KEY` 改为 `api_key: sk-xxx` 后，Gateway 仍然报 401。`grep` 确认 config 已更新，但错误持续。

### 根因

Gateway 进程在启动时一次性加载 `config.yaml` 到内存。**修改 config 文件不会自动热加载到运行中的 Gateway 进程**。必须重启 Gateway 才能让新 `api_key` 生效。

这与 `model`、`provider` 等参数不同——那些是每次 API 调用时动态读取的，但 `providers.*.api_key` 是在 Gateway 初始化时解析的。

### 正确流程

```bash
# 1. 修改 config
sed -i 's|api_key_env: BAILIAN_API_KEY|api_key: sk-xxx|' /root/.hermes/config.yaml

# 2. 验证格式
python3 -c "import yaml; yaml.safe_load(open('/root/.hermes/config.yaml')); print('YAML OK')"

# 3. 必须重启 Gateway
pkill -9 -f "hermes.*gateway" && sleep 2 && nohup hermes gateway > /var/log/hermes.log 2>&1 &

# 4. 等待 5 秒后验证新 PID 已启动
sleep 5
ps aux | grep "gateway.*run" | grep -v grep
```

### 验证新配置已加载

重启后检查新 PID 对应的进程是否读取了正确的 config：

```bash
# 方法 1：检查进程启动时间
ps -o pid,lstart,cmd -p $(pgrep -f "hermes.*gateway" | head -1)
# 确认 STARTED 是刚刚的时间，不是之前的

# 方法 2：检查日志中的 connected 时间
tail -5 /var/log/hermes.log | grep "connected"
# 确认 connected 时间戳是重启后的
```

---

## curl 200 ≠ Gateway 正常：双重 key 陷阱

### 现象

- `curl` 测试百炼 API 返回 **200** ✅
- 但 Gateway 调用百炼返回 **401** ❌
- 报错：`Incorrect API key provided`

### 根因

**curl 和 Gateway 读取的是两个不同的 key 来源**：

| 来源 | 读取位置 | 今天的情况 |
|:---|:---|:---|
| curl 测试 | `/root/.hermes/.env` 里的 `BAILIAN_API_KEY` | ✅ 真实 key，返回 200 |
| Gateway | `/root/.hermes/config.yaml` 里的 `providers.bailian.api_key` | ❌ 写入的是假 key（`***` 或硬编码的假值） |

### 诊断流程

当遇到"curl 200 但 Gateway 401"时：

```bash
# Step 1: 检查 curl 用的 key（来自 .env）
curl -s -o /dev/null -w '%{http_code}' \
  'https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions' \
  -H "Authorization: Bearer $(grep '^BAILIAN_API_KEY=' /root/.hermes/.env | cut -d= -f2)" \
  -H 'Content-Type: application/json' \
  -d '{"model":"qwen-plus","messages":[{"role":"user","content":"hi"}]}'
# → 如果 200，说明 .env 里的 key 是对的

# Step 2: 检查 config 里实际写入的 key
grep -A2 'bailian:' /root/.hermes/config.yaml | grep api_key
# → 如果看到 api_key: "sk-9faf8a9..." 且长度 35，说明是真实 key
# → 如果看到 api_key: "***" 或长度不对，说明写入的是 redacted/假值

# Step 3: 确认 Gateway 已重启加载新 config
ps -o pid,lstart,cmd -p $(pgrep -f "hermes.*gateway" | head -1)
# → 确认启动时间是在 config 修改之后
```

### 防御策略

**跨服务器操作时，绝不从 `env` 或 `os.environ` 读取 key 写入远程 config**：

```python
# ❌ 错误：从 env 读取，可能被 redact
key = os.environ.get('BAILIAN_API_KEY', '')  # 可能返回 "***"

# ✅ 正确：从源文件读取（绕过 redaction）
with open('/root/.hermes/.env', 'r') as f:
    for line in f:
        if line.startswith('BAILIAN_API_KEY='):
            key = line.split('=', 1)[1].strip()
            break

# ✅ 更正确：在目标服务器本地执行，读取本地的 .env
# ssh remote "KEY=\$(grep '^BAILIAN_API_KEY=' .env | cut -d= -f2); sed -i ..."
```

### 写入后的强制验证

```bash
python3 << 'PYEOF'
import yaml

d = yaml.safe_load(open('/root/.hermes/config.yaml'))
key = d.get('providers', {}).get('bailian', {}).get('api_key', '')

assert key != '***', 'FATAL: api_key was redacted to ***'
assert key != '', 'FATAL: api_key is empty'
assert len(key) == 35, f'FATAL: api_key length {len(key)} != 35'
assert key.startswith('sk-'), 'FATAL: api_key does not start with sk-'

print('api_key validation PASSED')
PYEOF
```

---

## SSH 脚本传输：Heredoc 必须用单引号

### 现象

通过 SSH 用 heredoc 传输 Python 修复脚本到远程服务器：

```bash
# ❌ 错误：双引号 heredoc，bash 会解析 $ 和反引号
ssh root@host "cat > /tmp/fix.py << EOF
import re
content = re.sub(r'fallback_providers:', 'fallback_model:', content)
EOF
python3 /tmp/fix.py"
```

执行后远程服务器上的 skill 文件被严重破坏，从几十 KB 膨胀到 **13MB**。

### 根因

Bash 在双引号 heredoc 中会：
- 解析 `$变量` → 替换为本地值或空字符串
- 解析 `` `命令` `` → 执行本地命令并替换输出
- 解析 `$(命令)` → 同上

Python 脚本中的正则表达式、字符串格式化符号被 bash 误解析，导致写入远程的文件内容完全错乱，重复输出、循环膨胀。

### 正确做法

**必须使用单引号 heredoc**：`<< 'EOF'` 或 `<< 'SCRIPT'`

```bash
# ✅ 正确：单引号 heredoc，bash 不解析内容
ssh root@host 'cat > /tmp/fix.py << '"'"'EOF'"'"'
import re
content = re.sub(r'fallback_providers:', 'fallback_model:', content)
EOF
python3 /tmp/fix.py'
```

或者更安全的做法：**先在本地写好脚本文件，再 scp 上传**：

```bash
# 1. 本地写好脚本
cat > /tmp/fix_fallback.py << 'EOF'
import yaml
# ... 修复逻辑 ...
EOF

# 2. scp 到远程
scp /tmp/fix_fallback.py root@101.32.247.135:/tmp/

# 3. 在远程执行
ssh root@101.32.247.135 "python3 /tmp/fix_fallback.py"
```

### 安全模板（复制即用）

```bash
#!/bin/bash
# safe-remote-script.sh — 安全地向远程服务器传输并执行 Python 脚本

HOST="root@101.32.247.135"
SCRIPT_LOCAL="/tmp/fix_script.py"
SCRIPT_REMOTE="/tmp/fix_script.py"

# 1. 在本地生成脚本（单引号 heredoc 保护）
cat > "$SCRIPT_LOCAL" << 'PYEOF'
import yaml, re

with open('/root/.hermes/config.yaml', 'r') as f:
    cfg = yaml.safe_load(f)

# 修复逻辑...

cfg['fallback_model'] = {'provider': 'bailian', 'model': 'qwen-plus'}

with open('/root/.hermes/config.yaml', 'w') as f:
    yaml.dump(cfg, f, default_flow_style=False, allow_unicode=True, sort_keys=False)

print('Fixed')
PYEOF

# 2. 上传到远程
scp "$SCRIPT_LOCAL" "$HOST:$SCRIPT_REMOTE"

# 3. 执行
ssh "$HOST" "python3 $SCRIPT_REMOTE"

# 4. 清理
ssh "$HOST" "rm -f $SCRIPT_REMOTE"
rm -f "$SCRIPT_LOCAL"
```

### 如果已经破坏了 skill 文件

```bash
# 检查文件大小是否异常
ls -lh /root/.hermes/skills/devops/hermes-gateway-troubleshooting/SKILL.md
# 正常应 < 100KB，如果 > 1MB 说明已破坏

# 立即删除破坏的文件（不影响 gateway 运行）
rm -f /root/.hermes/skills/devops/hermes-gateway-troubleshooting/SKILL.md
rm -f /root/.hermes/skills/devops/hermes-agent/SKILL.md

# 后续从备份或其他服务器恢复
```

---

## "每条消息都 fallback" 的认知澄清

### 用户误解

> "fallback 不用每条消息都是才进入，试几次才走的 fallback"

### 实际行为

Hermes 的 fallback 逻辑：
1. 请求主 provider（MiniMax）
2. 失败 → 按 `api_max_retries`（默认 3）重试主 provider
3. 3 次都失败 → **触发 fallback** 到 qwen-plus

**所以不是"每条消息都 fallback"，而是"每条消息先试 3 次 MiniMax，失败后才 fallback"。**

当 MiniMax 完全不可用时（如 Golden Blad 约束、5 小时窗口），每次请求都会经历：MiniMax 失败 ×3 → fallback。这不是配置问题，是正常行为。

### 优化选择

| 场景 | 建议 |
|------|------|
| MiniMax 暂时不可用（如 8 点前） | 临时切默认模型到 qwen-plus：`/model bailian:qwen-plus` |
| MiniMax 偶发不稳定 | 保持现状，fallback 会自动处理 |
| 想减少 fallback 频率 | 调高 `api_max_retries`（但不建议 >5） |

## 修复后强制验证（防反复）

修复后必须执行以下验证，确认配置不会被再次覆盖：

```bash
#!/bin/bash
set -e

echo "=== Fallback Config Verification ==="

# 1. YAML 格式
python3 -c "import yaml; d=yaml.safe_load(open('/root/.hermes/config.yaml')); print('✓ YAML OK')"

# 2. fallback_model 存在且为对象
python3 -c "
import yaml
d = yaml.safe_load(open('/root/.hermes/config.yaml'))
fm = d.get('fallback_model')
assert fm is not None, 'fallback_model missing'
assert isinstance(fm, dict), 'fallback_model must be dict, not list'
assert fm.get('provider') == 'bailian', 'provider must be bailian'
assert fm.get('model') == 'qwen-plus', 'model must be qwen-plus'
print('✓ fallback_model correct')
"

# 3. fallback_providers 不存在
python3 -c "
import yaml
d = yaml.safe_load(open('/root/.hermes/config.yaml'))
assert 'fallback_providers' not in d, 'fallback_providers must NOT exist'
print('✓ fallback_providers absent')
"

# 4. bailian provider 存在且正确
python3 -c "
import yaml
d = yaml.safe_load(open('/root/.hermes/config.yaml'))
b = d.get('providers', {}).get('bailian')
assert b is not None, 'bailian provider missing'
assert 'base_url' in b, 'base_url missing'
assert 'api_key' in b or 'api_key_env' in b, 'auth missing'
print('✓ bailian provider correct')
"

# 5. dashscope provider 不存在（防止混淆）
python3 -c "
import yaml
d = yaml.safe_load(open('/root/.hermes/config.yaml'))
assert 'dashscope' not in d.get('providers', {}), 'dashscope provider must NOT exist'
print('✓ dashscope absent')
"

# 6. minimax-cn 默认模型不变
python3 -c "
import yaml
d = yaml.safe_load(open('/root/.hermes/config.yaml'))
m = d.get('model', {})
assert m.get('default') == 'MiniMax-M2.7', 'default model changed'
assert m.get('provider') == 'minimax-cn', 'default provider changed'
print('✓ default model unchanged')
"

# 7. Gateway 进程运行
ps aux | grep -E 'hermes.*gateway' | grep -v grep > /dev/null && echo "✓ Gateway running" || echo "✗ Gateway NOT running"

echo "=== ALL CHECKS PASSED ==="
```

## 远程修复完整脚本（SSH 不稳定场景）

```bash
#!/bin/bash
HOST="root@101.32.247.135"
BAILIAN_KEY="${BAILIAN_API_KEY:-}"  # 从本地环境读取 key

for i in $(seq 1 60); do
    echo "[$i/60] Trying SSH..."
    
    if ssh -o ConnectTimeout=10 "$HOST" "echo OK" 2>/dev/null | grep -q OK; then
        echo "Connected. Running fix..."
        
        # 上传修复脚本
        ssh "$HOST" "cat > /tmp/fix_fb.py << 'PYEOF'
import yaml, re

with open('/root/.hermes/config.yaml', 'r') as f:
    cfg = yaml.safe_load(f)

# Remove wrong entries
if 'fallback_providers' in cfg:
    del cfg['fallback_providers']
if 'dashscope' in cfg.get('providers', {}):
    del cfg['providers']['dashscope']

# Set correct fallback
cfg['fallback_model'] = {'provider': 'bailian', 'model': 'qwen-plus'}

# Ensure bailian exists
cfg.setdefault('providers', {})
cfg['providers']['bailian'] = {
    'base_url': 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    'api_key_env': 'BAILIAN_API_KEY'
}

# Write with order preservation
class IndentDumper(yaml.SafeDumper):
    def increase_indent(self, flow=False, indentless=False):
        return super().increase_indent(flow, False)

with open('/root/.hermes/config.yaml', 'w') as f:
    yaml.dump(cfg, f, Dumper=IndentDumper, default_flow_style=False, allow_unicode=True, sort_keys=False)

print('Fixed')
PYEOF
python3 /tmp/fix_fb.py"
        
        # Restart
        ssh "$HOST" "curl -s http://127.0.0.1:18999/restart 2>/dev/null || (pkill -9 -f hermes; sleep 2; nohup hermes gateway > /var/log/hermes.log 2>&1 &)"
        
        echo "=== DONE ==="
        exit 0
    fi
    sleep 15
done

echo "FAILED after 60 retries"
exit 1
```

---

*记录时间：2026-05-27 | 服务器：微光（101.32.247.135） | 模型策略：MiniMax → bailian(qwen-plus)*
*更新：添加防御性修复策略、api_key_env vs api_key 权衡、"每条消息都 fallback" 认知澄清、强制验证脚本*
