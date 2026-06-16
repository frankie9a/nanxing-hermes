# 强制触发降级验证：修改 /etc/hosts 屏蔽主模型域名

## 用途
验证 fallback 降级链路是否真正生效，而不仅是 CLI 直接调用降级模型成功。

## 原理
通过修改 `/etc/hosts` 将主模型 API 域名指向 `127.0.0.1`，使主模型请求失败，从而强制触发自动降级到 fallback 模型。

## 操作步骤

### 1. 屏蔽主模型 API 域名

```bash
# 以 Kimi 为例
echo "127.0.0.1 api.moonshot.cn" | sudo tee -a /etc/hosts

# 以 MiniMax 为例
echo "127.0.0.1 api.minimax.chat" | sudo tee -a /etc/hosts

# 以百炼为例
echo "127.0.0.1 dashscope.aliyuncs.com" | sudo tee -a /etc/hosts
```

### 2. 触发请求，强制走降级

```bash
# 使用主模型名称触发，实际会降级到 fallback
hermes chat -m kimi-coding-cn:kimi-k2.6 -q "你好，请回复'降级测试成功'" -Q
```

### 3. 预期结果

如果降级链路正常，应返回 fallback 模型的响应：
```
session_id: 20260529_000318_aafa5f
降级测试成功
```

如果降级链路异常，会报错：
```
Error: All providers failed
# 或具体的连接错误
```

### 4. 恢复 hosts（必须执行！）

```bash
# 删除屏蔽条目
sudo sed -i '/127.0.0.1 api.moonshot.cn/d' /etc/hosts

# 验证已删除
grep "api.moonshot.cn" /etc/hosts || echo "已清除"
```

## 适用场景

| 场景 | 说明 |
|:---|:---|
| 修复 fallback 配置后 | 验证自动降级是否真正生效 |
| 新增 fallback 模型后 | 确认新链路可用 |
| 定期巡检 | 验证降级链路健康状态 |
| 版本升级后 | 确认升级未破坏 fallback |

## 注意事项

1. **恢复 hosts 操作必须执行**：否则影响后续正常请求
2. **此方法仅验证降级链路**，不验证降级触发条件（如 429、超时等）
3. **验证完成后应生成 Golden Config 备份**
4. **不要在生产高峰期执行**：屏蔽主模型期间，所有请求都会走降级

## 历史记录

- **2026-05-28**：南星服务器验证 DeepSeek fallback 链路，确认 `deepseek:deepseek-v4-pro` 降级正常
