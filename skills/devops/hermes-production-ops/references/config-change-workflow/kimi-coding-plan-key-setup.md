# Kimi Coding Plan API Key 配置指南

## 背景

Kimi 提供两种 API 账户：
1. **按量付费账户** — 通过 `KIMI_API_KEY` 环境变量或标准 api_key 配置
2. **Coding Plan 订阅** — 99元/月，专用 API key，与按量付费账户分离

## 问题现象

2026-05-30 前后，南星切换 `kimi-for-coding` 为主模型后，模型调用返回 401 或"欠费"错误。排查发现：

- `KIMI_API_KEY` 环境变量为空
- `kimi-coding` provider 的 `api_key` 未配置
- 实际 Coding Plan 专用 key 可用，但未被使用

## 解决方案

在 `config.yaml` 中直接硬编码 Coding Plan 专用 key：

```yaml
providers:
  kimi-coding:
    base_url: https://api.moonshot.cn/v1
    api_key: "sk-kimi-bxBkH4Yh7R0005MldcNVOK3MwQ84SjWXlglEGbIaQ6WZlca9KCfwDCnTTmCc08BW"
```

## 关键区别

| 属性 | 按量付费 | Coding Plan |
|------|---------|-------------|
| 价格 | 按 token 计费 | 99元/月固定 |
| API Key | `KIMI_API_KEY` 环境变量 | 专用 key，硬编码 |
| 适用模型 | kimi-k2.6 等 | kimi-for-coding |
| 账户分离 | 是 | 是 |

## 注意事项

1. **不要依赖 `KIMI_API_KEY` 环境变量** — 该变量在服务器环境中通常为空
2. **Coding Plan key 需要硬编码** — 这是当前唯一可靠的方式
3. **key 与 provider 绑定** — `kimi-coding` provider 必须使用 Coding Plan key，`kimi-for-coding` provider（如存在）可能使用不同 key
4. **定期检查订阅状态** — Coding Plan 按月订阅，过期后需续费

## 验证命令

```bash
# 验证 key 是否配置
python3 -c "import yaml; d=yaml.safe_load(open('~/.hermes/config.yaml')); print('Key configured:', bool(d['providers']['kimi-coding'].get('api_key')))"

# 验证模型调用
hermes chat -q "回复'测试成功'" --model kimi-coding:kimi-for-coding -Q
```

## 历史记录

- 2026-05-30：发现 401 问题，定位到 key 未传入
- 2026-06-04：切换 kimi-for-coding 为主模型，硬编码 key 生效
- 2026-06-05：巡检脚本硬编码问题修复（同步更新 gateway-health-check.py）
