# hermes-restarter.py 环境变量遗漏

> 微光服务器 2026-05-31 实战场

## 问题

微光 Gateway 配置 `model: deepseek-pro/deepseek-v4-pro`，provider 使用 `${DEEPSEEK_API_KEY}` 引用环境变量。Gateway 进程实际无此 key，导致：
- deepseek-pro → 401 → 失败
- fallback_providers → 也无 key → 失败
- model_catalog 自动发现 → 落到 minimax-cn → 429 限流

## 根因

`hermes-restarter.py` (v2.2) 的 `_load_env()` 函数只解析 FEISHU 凭据：

```python
def _load_env(force=False) -> dict:
    # ...
    app_id = env.get("FEISHU_APP_ID", "") or os.environ.get("FEISHU_APP_ID", "")
    app_secret = env.get("FEISHU_APP_SECRET", "") or os.environ.get("FEISHU_APP_SECRET", "")
```

API keys (DEEPSEEK_API_KEY, BAILIAN_API_KEY, MINIMAX_CN_API_KEY) 虽然也在 `.env` 中，但未被 restarter 显式读取。restarter 启动 Gateway 时使用 `subprocess.Popen(env={**os.environ})`，但 Gateway 子进程的 `/proc/<pid>/environ` 文件大小为 0 字节，表明环境变量未成功传递。

## 关键线索

```bash
# Restarter 有 key
cat /proc/<restarter_pid>/environ | tr '\0' '\n' | grep DEEPSEEK
# → DEEPSEEK_API_KEY=sk-...

# Gateway 无 key  
strings /proc/<gateway_pid>/environ | grep DEEPSEEK
# → (空)
```

## 正确修复

1. systemd unit 显式注入：
```ini
[Service]
Environment="DEEPSEEK_API_KEY=sk-ae2..."
Environment="BAILIAN_API_KEY=sk-9fa..."
```

2. 或修改 restarter 在启动 Gateway 前：
```python
env_file = '/root/.hermes/.env'
if os.path.exists(env_file):
    with open(env_file) as f:
        for line in f:
            if '=' in line and not line.startswith('#'):
                k, v = line.strip().split('=', 1)
                os.environ[k.strip()] = v.strip().strip('"').strip("'")
```

## 严禁

- ❌ 在 config.yaml 中硬编码 API key（备份泄露、版本控制泄露、key 轮换困难）
- ❌ 修改 hermes 入口脚本注入 env（破坏性、升级时丢失）

## 验证

```bash
GWPID=$(ps aux | grep 'gateway run' | grep -v grep | awk '{print $2}')
strings /proc/$GWPID/environ | grep DEEPSEEK
# 应返回完整 key
```
