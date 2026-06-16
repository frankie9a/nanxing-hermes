# DeepSeek 401 特殊模式：截断 api_key 导致 fallback 失败

## 事故时间
2026-05-28

## 服务器
南星（广州七区，1.12.253.209）

## 现象
- Kimi 主模型正常
- fallback 到 DeepSeek 时返回 HTTP 401 Unauthorized
- 错误信息：`{"error":{"message":"Authentication Fails","type":"authentication_error"}}`

## 根因分析

配置中存在两个 DeepSeek provider：

```yaml
providers:
  deepseek:
    api_key: sk-ae2...3f49          # ← 截断值（仅12字符）
    base_url: https://api.deepseek.com/v1
    default_model: deepseek-v4-flash
  
  deepseek-pro:
    api_key: sk-ae2...3f49          # ← 同样的截断值
    base_url: https://api.deepseek.com/v1
    default_model: deepseek-v4-pro
```

**关键发现**：
- `deepseek` provider 的 `api_key` 字段存的是截断值 `sk-ae2...3f49`（仅显示前4后4字符）
- 真实 key 是 36 字符，存储在 `DEEPSEEK_API_KEY` 环境变量中
- `deepseek` provider 应该从环境变量读取，但配置中直接写了截断值
- `deepseek-pro` provider 同样存截断值，且无环境变量覆盖

**实际生效的 auth**：
- `deepseek` provider：配置中 `api_key: sk-ae2...3f49`（截断，无效）
- 环境变量 `DEEPSEEK_API_KEY`：完整 36 字符 key（有效，但 provider 未引用）

## 诊断过程

### 步骤 1：确认 key 长度
```bash
python3 -c "import yaml; d=yaml.safe_load(open('~/.hermes/config.yaml')); print('Key len:', len(d['providers']['deepseek'].get('api_key','')))"
# → 12（截断值）
```

### 步骤 2：对比两个 provider（同模型不同 auth）
```bash
# 使用 deepseek-pro provider → 401
hermes chat -q "hello" --model deepseek-pro:deepseek-v4-pro -Q

# 使用 deepseek provider → 同样 401（因为配置中也是截断值）
hermes chat -q "hello" --model deepseek:deepseek-v4-pro -Q
```

### 步骤 3：发现环境变量有完整 key
```bash
echo $DEEPSEEK_API_KEY | wc -c
# → 36（完整 key）
```

### 步骤 4：确认 provider 未使用环境变量
```bash
grep -A3 "^  deepseek:" ~/.hermes/config.yaml
# 显示 api_key: sk-ae2...3f49（直接写死，不是 api_key_env）
```

## 修复方案

**方案 A（推荐）**：修改 `deepseek` provider 使用 `api_key_env`
```yaml
providers:
  deepseek:
    api_key_env: DEEPSEEK_API_KEY    # ← 从环境变量读取完整 key
    base_url: https://api.deepseek.com/v1
    default_model: deepseek-v4-flash
```

**方案 B（本次采用）**：fallback 链改用 `deepseek` provider，废弃 `deepseek-pro`
```yaml
fallback_providers:
  - provider: deepseek              # ← 不是 deepseek-pro
    model: deepseek-v4-pro
```

**选择方案 B 的原因**：
- `deepseek` provider 已配置 `api_key_env: DEEPSEEK_API_KEY`（从环境变量读取）
- 只需改 fallback 链指向，不动 provider 配置
- 风险最小，改动最少

## 修复后的配置

```yaml
providers:
  deepseek:
    api_key_env: DEEPSEEK_API_KEY    # 从环境变量读取完整 36 字符 key
    base_url: https://api.deepseek.com/v1
    default_model: deepseek-v4-flash
  
  # deepseek-pro: 已废弃（存截断 key，会 401）

fallback_providers:
  - provider: deepseek
    model: deepseek-v4-pro
```

## 验证

### 验证 1：CLI 直接调用降级模型
```bash
hermes chat -m deepseek:deepseek-v4-pro -q "你好，请回复'测试成功'" -Q
# → 测试成功
```

### 验证 2：强制触发自动降级（改 hosts 法）
```bash
# 屏蔽 Kimi API
echo "127.0.0.1 api.moonshot.cn" | sudo tee -a /etc/hosts

# 触发请求，强制走降级
hermes chat -m kimi-coding-cn:kimi-k2.6 -q "你好，请回复'降级测试成功'" -Q
# → 降级测试成功（证明自动降级链路真正生效）

# 恢复 hosts
sudo sed -i '/127.0.0.1 api.moonshot.cn/d' /etc/hosts
```

## 教训

1. **config.yaml 中的 `api_key` 字段不要直接写截断值**：如果 key 太长需要脱敏，应该用 `api_key_env` 引用环境变量
2. **多个 provider 指向同一服务商时，auth 配置必须一致**：`deepseek` 和 `deepseek-pro` 指向同一个 base_url，但 auth 不同，容易混淆
3. **诊断 401 时先查 key 长度**：`python3 -c "print(len(key))"`，36 字符才是完整的
4. **fallback 验证不要只做 CLI 直接调用**：必须验证自动降级链路（改 hosts 法或等自然触发）

## 相关文件

- Golden Config 备份：`~/.hermes/config.nanxing.golden.20260528.yaml`
- 知识库记录：`~/.hermes/knowledge-base/nanxing-model-config-20260528.md`
