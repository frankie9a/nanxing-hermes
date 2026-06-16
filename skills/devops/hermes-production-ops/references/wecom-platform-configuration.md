# WeCom (Enterprise WeChat) 平台配置参考

> 吸收自 `wecom-configuration` 独立 skill（2026-06-09 合并至 hermes-production-ops）。

## 前提条件

- WeCom 企业号管理员权限
- 已创建企业微信 AI Bot
- Hermes Agent v0.12+

## 环境变量

```bash
# 必需
WECOM_BOT_ID=your-bot-id
WECOM_SECRET=your-secret

# 推荐
WECOM_GROUP_POLICY=open
WECOM_DM_POLICY=open
WECOM_HOME_CHANNEL=chat_id
```

## 配置文件

```yaml
platforms:
  wecom:
    enabled: true
    extra:
      bot_id: "${WECOM_BOT_ID}"
      secret: "${WECOM_SECRET}"
      group_policy: "open"
      dm_policy: "open"
```

## 依赖检查

```bash
pip list | grep -i 'aiohttp\|httpx\|cryptography'
```

## 常见问题

| 问题 | 诊断 | 修复 |
|------|------|------|
| `WECOM_BOT_ID and WECOM_SECRET are required` | 环境变量缺失 | 添加至 `.env` |
| Bot 连接但无响应 | platform config 为空或禁用 | 设置 `platforms.wecom.enabled: true` |
| 认证失败 | 凭据无效或网络问题 | 在企微管理后台验证 Bot ID/Secret |
| 媒体解密失败 | 缺少 cryptography 包 | `pip install cryptography` |
| 平台未加载 | 手动编辑 YAML 导致语法错误 | 始终使用 `hermes gateway setup` |

## 验证步骤

1. 确认 WeCom 环境变量存在
2. 验证 `platforms.wecom` 配置正确
3. 确保已执行 `hermes gateway setup`
4. 运行 `hermes gateway list` — 应显示 `✓ wecom`
5. 重启 gateway: `hermes gateway restart`
6. 在企微群发送测试消息

## 主动发送限制

参见 `hermes-production-ops` 的「企微通道限制与主动推送」章节。WeCom AI Bot WebSocket 不支持：
- 群聊主动发起消息
- DM 主动发送使用 `open_userid`（格式与 `channel_directory` 中的 `userid` 不同）

## 参考

- [WeCom Official Documentation](https://work.weixin.qq.com/)
- [Hermes WeCom Setup Guide](https://hermes-agent.nousresearch.com/docs/user-guide/messaging/wecom)
