# 模型参数调教安全规范

## User Policy（老唐底线）

> "你可以备份之后改配置文件，但是你不要改出来整个模型服务都不可用了，这是底线。"

## 安全执行流程

### Step 1：备份
```bash
cp ~/.hermes/config.yaml ~/.hermes/config.yaml.bak.$(date +%Y%m%d_%H%M%S)
```

### Step 2：确认透传机制
在修改任何参数前，必须先确认 Hermes v0.14.0 是否将该参数透传给模型 API。

检查方法：
```bash
grep -r "temperature\|top_p\|max_tokens" ~/.hermes/hermes-agent-v0.14.0/venv/lib/python3.12/site-packages/hermes_cli/ | grep -v __pycache__
```

如果代码中没有对应参数的处理逻辑，改 config.yaml 也没用。

### Step 3：只改低风险参数

| 参数 | 风险等级 | 说明 | 推荐值（Agent 场景） |
|------|---------|------|---------------------|
| `temperature` | 低 | 仅影响输出随机性 | 0.2-0.3 |
| `top_p` | 低 | 仅影响采样策略 | 0.8-0.9 |
| `max_tokens` | 低 | 仅控制输出长度上限 | 4096-8192 |
| `model` | **中** | 当前已验证可用时不动 | 非必要不动 |
| `provider` | **高** | 动了可能直接连不上 API | 非必要不动 |
| `base_url` | **高** | 核心连接配置 | 非必要不动 |
| `api_key` | **高** | 认证信息 | 非必要不动 |

### Step 4：单参数验证
改完一个参数后，立即发送测试消息验证服务正常，再改下一个。

禁止批量修改多个参数后统一验证。

## Kimi K2.6 专属调优建议

### 已确认可改的配置

这些配置在 v0.14.0 中已验证可热加载，无需重启：

| 配置项 | 当前值 | 推荐值 | 状态 |
|--------|--------|--------|------|
| `checkpoints.enabled` | false | **true** | 已修改 ✅ |
| `logging.max_size_mb` | 5 | **50** | 已修改 ✅ |
| `logging.backup_count` | 3 | **7** | 已修改 ✅ |
| `web.search_backend` | "" | **searxng** | 已修改 ✅ |
| `compression.enabled` | true | true | 无需修改 ✅ |
| `memory.memory_enabled` | true | true | 无需修改 ✅ |

### 尚未确认透传的参数

| 参数 | 状态 | 说明 |
|------|------|------|
| `temperature` | 未确认 | 需先验证 Hermes 是否将此参数透传给 Kimi API |
| `top_p` | 未确认 | 同上 |
| `max_tokens` | 未确认 | 同上 |

## 历史记录

- 2026-05-26: 南星完成配置热加载优化（checkpoints、logging、search_backend），服务零中断。Kimi 参数调教暂缓等待透传机制确认。
