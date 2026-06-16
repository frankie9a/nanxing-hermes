# 双 Golden Config 同步陷阱（2026-06-08 微光事故）

## 问题

你修改了 `config.yaml` 禁用了某个渠道（如微信），验证 `grep -c weixin /root/.hermes/config.yaml` 返回 0，但 5 分钟后该渠道又"复活"了。

## 根因：存在两个 golden config，且 config-guard.py 自动回滚

微光服务器上存在**两个** golden config 文件：

| 文件 | 路径 | 用途 |
|------|------|------|
| Golden #1 | `/root/.hermes/config.yaml.golden` | 人工创建的备份 |
| Golden #2 | `/root/.hermes/backups/golden-config.yaml` | **config-guard.py 的权威源** |

**自动回滚链**：

```
你改了 config.yaml（删微信）
  → 验证通过
    → config-guard.py 每 X 分钟检测
      → 发现 config.yaml ≠ backups/golden-config.yaml
        → 自动从 golden 恢复 config.yaml
          → 微信复活
            → Gateway 重连微信
              → rate limit → 重启循环
```

## 隐患形成原因

1. **历史遗留**：之前的运维在不同时间点创建了 golden config，路径不一致
2. **只改主配置**：运维时只修改了 `config.yaml`，忘记同步所有 golden
3. **config-guard.py 存在**：尽管不在 crontab 中，可能被 gateway-watchdog 或其他机制触发

## 修复三步法（不可省略任一步）

```bash
# Step 1: 修改 config.yaml（正常操作）

# Step 2: 同步所有 golden config（必须！）
cp /root/.hermes/config.yaml /root/.hermes/config.yaml.golden
cp /root/.hermes/config.yaml /root/.hermes/backups/golden-config.yaml

# Step 3: 禁用 config-guard.py（防后续自动回滚）
mv /root/.hermes/scripts/config-guard.py \
   /root/.hermes/scripts/config-guard.py.disabled-$(date +%Y%m%d-%H%M%S)
```

## 验证

```bash
# 所有 golden 中的 weixin 引用必须为 0
grep -c weixin /root/.hermes/config.yaml.golden
grep -c weixin /root/.hermes/backups/golden-config.yaml

# config-guard 必须不存在或仅 .disabled
ls /root/.hermes/scripts/config-guard.py* 2>/dev/null
# 期望：config-guard.py.disabled-*（只有 disabled 版本）
```

## 通用原则

> **任何涉及渠道/platform 增删的配置变更，必须同步更新所有 golden config 文件，并确认 config-guard 已禁用。**

| 变更类型 | golden 同步 | 禁 config-guard |
|----------|-----------|----------------|
| 改 model.default | 建议同步 | 不需要 |
| 增/删 provider | 必须同步 | 不需要 |
| 增/删消息平台 | **必须同步** | **必须禁用** |
| 改 fallback 链 | 建议同步 | 不需要 |
