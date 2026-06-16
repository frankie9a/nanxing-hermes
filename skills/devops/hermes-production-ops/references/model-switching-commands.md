# 微光服务器模型切换指令速查

> 微光服务器（腾讯云新加坡，101.32.247.135）当前模型策略与切换指令。
> 最后更新：2026-05-28

---

## 三模型策略

| 角色 | Provider | Model | 说明 |
|:---|:---|:---|:---|
| **默认主模型** | `minimax-cn` | `MiniMax-M2.7` | 日常任务、代码生成 |
| **Fallback** | `bailian` | `qwen-plus` | MiniMax 限流/故障时自动降级 |
| **商业战略分析（按需）** | `zai` | `glm-5` | 老唐指定用于战略分析，不进入 fallback 链 |

---

## 1. 聊天中临时切换（当前会话生效，重启后恢复默认）

| 目标模型 | 指令 |
|:---|:---|
| qwen-plus | `/model bailian:qwen-plus` |
| MiniMax-M2.7 | `/model minimax-cn:MiniMax-M2.7` |
| glm-5 | `/model zai:glm-5` |

> 格式严格为 `provider:model`，中间不能有空格。

---

## 2. 永久切换（改 config + 重启 Gateway）

### 切到 qwen-plus
```bash
sed -i 's/^  default: .*/  default: qwen-plus/' /root/.hermes/config.yaml && \
sed -i 's/^  provider: .*/  provider: bailian/' /root/.hermes/config.yaml && \
pkill -9 -f "hermes.*gateway" && sleep 2 && nohup hermes gateway > /var/log/hermes.log 2>&1 &
```

### 切到 MiniMax-M2.7
```bash
sed -i 's/^  default: .*/  default: MiniMax-M2.7/' /root/.hermes/config.yaml && \
sed -i 's/^  provider: .*/  provider: minimax-cn/' /root/.hermes/config.yaml && \
pkill -9 -f "hermes.*gateway" && sleep 2 && nohup hermes gateway > /var/log/hermes.log 2>&1 &
```

### 切到 glm-5（需 zai provider 已配置）
```bash
sed -i 's/^  default: .*/  default: glm-5/' /root/.hermes/config.yaml && \
sed -i 's/^  provider: .*/  provider: zai/' /root/.hermes/config.yaml && \
pkill -9 -f "hermes.*gateway" && sleep 2 && nohup hermes gateway > /var/log/hermes.log 2>&1 &
```

---

## 3. 交互式选择

```bash
hermes model
```
按提示选择，选完后需要重启 Gateway 生效。

---

## 4. 验证当前配置

```bash
grep -A2 '^model:' /root/.hermes/config.yaml
```

---

## 5. 交叉验证（发消息测试）

发送测试消息后，检查响应是否来自预期模型。

---

## 注意事项

1. **glm-5 需 zai provider 已配置**：如果配置中没有 `zai` provider，切换会失败。确认 `config.yaml` 中有：
   ```yaml
   providers:
     zai:
       base_url: https://open.bigmodel.cn/api/paas/v4
       api_key: "sk-xxx"
   ```

2. **重启 Gateway 是必需步骤**：修改 config 后必须重启才能加载新配置。

3. **fallback 自动降级**：MiniMax 不可用时，fallback 会自动切到 qwen-plus，无需手动切换。
