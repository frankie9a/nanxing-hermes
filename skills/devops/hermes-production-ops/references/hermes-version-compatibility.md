# Hermes 版本升级配置格式兼容性对照

> **核心警告**：Hermes 升级时，配置文件格式可能发生不兼容变更。如果 skills 没有同步更新，会导致配置写错、fallback 失效、甚至 Gateway 无法启动。
> 
> **实际案例**（2026-05-27）：微光服务器 v0.13 → v0.14 升级后，`hermes-gateway-troubleshooting` skill 仍在教写 `fallback_providers` （列表格式），导致 fallback 配置崩溃，报错 `No LLM provider configured`。

---

## 关键版本差异对照表

### `fallback` 配置键

| 版本 | 配置键名 | 格式 | 示例 |
|:---|:---|:---|:---|
| v0.13 及以前 | `fallback_providers` | 列表（支持多级 fallback） | `fallback_providers: [zai, bailian]` |
| **v0.14** | **`fallback_model`** | **对象**（单层 fallback） | `fallback_model: {provider: bailian, model: qwen-plus}` |

### `providers` 块内容差异

| 版本 | provider 标识 | 注意事项 |
|:---|:---|:---|
| v0.13 | `平台名称` 可能不一致 | `dashscope` 和 `bailian` 混用不稳定 |
| **v0.14** | **必须与 `providers` 键名完全一致** | `bailian` 是正式 provider 标识，`dashscope` 不应出现在 providers 列表中 |

### 环境变量 vs 直接 `api_key`

| 方案 | v0.13 | v0.14 | 推荐场景 |
|:---|:---|:---|:---|
| `api_key_env` | 支持 | 支持 | systemd 管理，有 `EnvironmentFile=` |
| `api_key` | 支持 | 支持 | restarter 管理、环境变量继承问题 |

---

## 升级前兼容性审计清单

在执行 Hermes 版本升级前，必须完成以下检查：

### Step 1：确认当前版本

```bash
hermes --version  # 如 v0.14.0
```

### Step 2：读取当前 config.yaml 并识别旧格式

```bash
python3 -c "
import yaml
with open('/root/.hermes/config.yaml', 'r') as f:
    d = yaml.safe_load(f)

issues = []
if 'fallback_providers' in d:
    issues.append('ERROR: fallback_providers 存在，v0.14 应改为 fallback_model')
if 'fallback_model' not in d:
    issues.append('WARN: fallback_model 未设置')
if 'dashscope' in d.get('providers', {}):
    issues.append('WARN: dashscope provider 存在，v0.14 应统一为 bailian')

for issue in issues:
    print(issue)
if not issues:
    print('OK: 格式兼容')
"
```

### Step 3：检查 skills 是否过时

```bash
# 搜索 skills 中的过时语法
grep -r 'fallback_providers' /root/.hermes/skills/ 2>/dev/null
```

如果发现 skills 仍在使用 `fallback_providers`，必须先更新 skill，再升级 Hermes。

### Step 4：备份并迁移

```bash
# 备份
cp /root/.hermes/config.yaml /root/.hermes/config.yaml.bak.pre-v0.14-migration

# 自动迁移脚本见 scripts/migrate-fallback-v13-to-v14.py
```

---

## 安全迁移脚本（v0.13 → v0.14）

```python
#!/usr/bin/env python3
"""将 fallback_providers 格式迁移为 fallback_model。
输入：旧版 config.yaml
输出：新版 config.yaml（保留历史备份）
"""
import yaml, sys, shutil
from pathlib import Path

config_path = Path('/root/.hermes/config.yaml')
backup_path = config_path.with_suffix('.yaml.bak.pre-v0.14-migration')

# 备份
shutil.copy(config_path, backup_path)

with open(config_path, 'r') as f:
    cfg = yaml.safe_load(f)

# 1. 迁移 fallback_providers → fallback_model
if 'fallback_providers' in cfg:
    old = cfg.pop('fallback_providers')
    if isinstance(old, list) and len(old) > 0:
        # 取第一个作为 fallback_model
        first = old[0]
        if isinstance(first, str):
            # ["bailian"] 格式
            cfg['fallback_model'] = {'provider': first, 'model': 'qwen-plus'}
        elif isinstance(first, dict):
            # [{"provider": "bailian", "model": "qwen-plus"}] 格式
            cfg['fallback_model'] = first
        else:
            cfg['fallback_model'] = {'provider': 'bailian', 'model': 'qwen-plus'}
    else:
        cfg['fallback_model'] = {'provider': 'bailian', 'model': 'qwen-plus'}
    print(f'Migrated fallback_providers → fallback_model: {cfg[\"fallback_model\"]}')

# 2. 统一 provider 标识
providers = cfg.get('providers', {})
if 'dashscope' in providers:
    # 将 dashscope 内容合并到 bailian（如果 bailian 不存在）
    dashscope = providers.pop('dashscope')
    if 'bailian' not in providers:
        providers['bailian'] = {
            'base_url': dashscope.get('base_url', 'https://dashscope.aliyuncs.com/compatible-mode/v1'),
            'api_key_env': dashscope.get('api_key_env', 'BAILIAN_API_KEY')
        }
        print('Merged dashscope → bailian')

# 3. 确保 bailian 存在
if 'bailian' not in providers:
    providers['bailian'] = {
        'base_url': 'https://dashscope.aliyuncs.com/compatible-mode/v1',
        'api_key_env': 'BAILIAN_API_KEY'
    }
    print('Added bailian provider')

# 写回
class IndentDumper(yaml.SafeDumper):
    def increase_indent(self, flow=False, indentless=False):
        return super().increase_indent(flow, False)

with open(config_path, 'w') as f:
    yaml.dump(cfg, f, Dumper=IndentDumper, default_flow_style=False, allow_unicode=True, sort_keys=False)

print(f'Backup saved to: {backup_path}')
print('Migration complete. Restart gateway to apply.')
```

---

## Skill 版本同步检查

Hermes 升级后，**skills 必须同步更新**。过时 skill 是配置错误的主要根因。

### 检查方法

```bash
# 检查所有 skills 中的过时语法
grep -rE 'fallback_providers|default_provider' /root/.hermes/skills/ 2>/dev/null
```

### 必须更新的语法

| 过时语法 | 新版语法 | 影响 |
|:---|:---|:---|
| `fallback_providers:` | `fallback_model:` | fallback 失效 |
| `default_provider:` | `model.provider` | 默认模型不生效 |
| `dashscope` 作 provider 名 | `bailian` 作 provider 名 | Provider 加载失败 |
| `api_key: ${ENV_VAR}` | `api_key_env: ENV_VAR` | 认证失败 |

---

## 红线：防止 Agent 自作主修改配置

> **老唐强制要求**：用户说"优化"不等于可以随便改配置键名、provider 名称、格式。

### 正确流程

1. **用户说优化** → 先确认需求："您想减少 fallback 触发频率，还是临时切换默认模型？"
2. **确认后** → 备份 config
3. **执行前** → 确认当前 Hermes 版本和对应的正确格式
4. **执行** → 使用最小化修改（sed/re.sub），避免 yaml.dump 整体重写
5. **验证** → 执行强制验证脚本

### 为什么避免 `yaml.dump` 整体重写

`yaml.dump()` 会：
- 丢失所有注释
- 改变键的排列顺序
- 可能意外删除其他 provider 定义
- 把 `api_key_env` 变成 `api_key`（如果环境变量已加载）

**正确做法**：
```python
import re

with open('/root/.hermes/config.yaml', 'r') as f:
    content = f.read()

# 最小化替换，保留其他所有内容
content = content.replace('fallback_providers:', 'fallback_model:')
# 删除列表格式的 dash
content = re.sub(r'^(fallback_model:\s*\n)\s+-\s+', r'\1  ', content, flags=re.M)

with open('/root/.hermes/config.yaml', 'w') as f:
    f.write(content)
```

---

*Created: 2026-05-27 | 基于微光服务器 v0.13 → v0.14 迁移实战经验*