# MiniMax M3 + Token Plan 迁移指南

> 收录日期：2026-06-09 | 来源：微光 MiniMax M2.7→M3 切换 + Token Plan Key 迁移

## 关键差异

| 维度 | 按量付费（旧） | Token Plan（新） |
|------|-------------|----------------|
| Key 格式 | `sk-` 开头 | **`sk-cp-` 开头** |
| 端点 | `api.minimaxi.com/anthropic`（兼容层） | **`api.minimaxi.com/v1`（原生）** |
| 认证 | Bearer Token | Bearer Token |
| 模型 M3 | ✅ 可用 | ✅ 可用 |

## M3 特性

- **推理模型**：返回 `<think>...</think>` 思考过程，content 在 think 标签后
- 1M token 上下文窗口（M2.7 仅 200K）
- Terminal-Bench 2.1: 66.0%（M2.7 不参与此项）
- 15x 速度提升
- 同价

## 切换步骤

### 1. 验证 Token Plan Key 连通性

```bash
python3 << 'PYEOF'
import requests

key = "sk-cp-<your_token_plan_key>"
resp = requests.post("https://api.minimaxi.com/v1/chat/completions",
    headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"},
    json={"model": "MiniMax-M3", "messages": [{"role": "user", "content": "hi"}], "max_tokens": 20},
    timeout=10
)
print(f"Status: {resp.status_code}")
if resp.status_code == 200:
    print("✓ Token Plan + M3 可用")
else:
    print(resp.json())
PYEOF
```

### 2. 更新 config.yaml

```yaml
providers:
  minimax-cn:
    base_url: https://api.minimaxi.com/v1          # 从 /anthropic 改为原生端点
    api_key: "sk-cp-<token_plan_key>"              # Token Plan Key
    default_model: MiniMax-M3                       # M2.7 → M3

model:
  default: MiniMax-M3
  provider: minimax-cn
```

### 3. 重启 Gateway

provider 变更（base_url + api_key）必须重启 Gateway。

### 4. 验证

```bash
# 检查无微信连接
journalctl -u hermes --since '30 sec ago' | grep -ci weixin  # 期望 0
# 检查飞书连接正常
journalctl -u hermes --since '30 sec ago' | grep -c "Lark.*connected"  # 期望 ≥1
```

## 官方文档路径

MiniMax 官方推荐配置（`hermes model` 交互式）：
1. Provider → MiniMax China (mainland China endpoint)
2. 输入 Token Plan 订阅 Key
3. 模型 → MiniMax-M3

文档：https://platform.minimaxi.com/docs/token-plan/hermes-agent

## 回滚

如需回退到按量付费 + Anthropic 兼容端点：

```yaml
providers:
  minimax-cn:
    base_url: https://api.minimaxi.com/anthropic
    api_key_env: MINIMAX_CN_API_KEY
    default_model: MiniMax-M2.7
```

或直接恢复备份：`cp config.yaml.bak.tokenplan-YYYYMMDD-HHMMSS config.yaml`
