# 推理模型优化配方（MiniMax M3 实战）

## 场景
以 MiniMax M3 等推理模型作为 Hermes 主力时，三处配置优化可显著提升稳定性和成本效率。

## 三项配方

### 1. 稳定性：Provider 级重试+超时

```yaml
providers:
  minimax-cn:
    max_retries: 2           # 失败先重试，不立刻切 fallback
    request_timeout: 120     # 推理模型慢，给足时间
```

**为什么有效**：推理模型偶发超时（非真正宕机），重试即可恢复，避免无谓的 fallback 切换。

### 2. 成本：启用 Curator + 短间隔

```yaml
curator:
  enabled: true
  interval_hours: 12        # 默认 168h → 12h，及时压缩长会话
```

**为什么有效**：推理模型单次调用 token 消耗大，长会话（如 v0.16 的 12GB sessions）会迅速耗尽 Token Plan 配额。curator 自动提炼会话精华，减少记忆膨胀。

### 3. 精度：模型级参数约束

```yaml
models:
  MiniMax-M3:
    provider: minimax-cn
    temperature: 0.3         # 分析任务偏低稳（0.1 代码，0.3 分析）
    max_tokens: 32000        # 16K~32K，分析报告不能太短
    context_window: 131072   # 128K 上下文，M3 支持 1M 但 Hermes 下 128K 够用
```

**为什么有效**：
- `temperature: 0.3`：分析决策类任务不需要高创意（>0.7）。代码任务可压到 0.1
- `max_tokens: 32000`：分析报告天然需要长输出，4096 远不够。MiniMax M3 在长输出下质量比 Claude 更稳
- `context_window: 131072`：让 M3 的 MSA 稀疏注意力优势发挥出来，长文档分析不会因上下文截断丢信息

> ⚠️ M3 支持 1M token 上下文（MSA 架构），但 Hermes v0.14 的实用上限约 128K。更高的值可能导致 OOM。

## 部署后验证

```bash
# 确认配置生效
grep -A5 "minimax-cn:" /root/.hermes/config.yaml
grep -A3 "curator:" /root/.hermes/config.yaml
grep -A4 "MiniMax-M3" /root/.hermes/config.yaml

# 重启 Hermes（Provider/Model 变更需重启）
pkill -f "hermes gateway run"
# watchdog 自动拉起，30s 内恢复
```

## 适用范围

- MiniMax M3 / M2.7
- DeepSeek V4 Pro / Flash
- Kimi K2.6
- 任何推理类模型均可套用此配方
