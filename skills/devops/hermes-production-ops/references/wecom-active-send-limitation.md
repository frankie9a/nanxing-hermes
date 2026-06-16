# 企微 WeCom 主动发送限制技术详解

## 问题描述

Hermes v0.14.0 的 WeCom 适配器使用企微 AI Bot WebSocket 协议连接到 `wss://openws.work.weixin.qq.com`。该协议对主动发送有严格限制，导致 `send_message` 工具无法向企微群聊主动推送消息。

## 根本原因

### WebSocket 命令区别

| 命令 | 含义 | 群聊支持 | 单聊支持 |
|------|------|---------|---------|
| `APP_CMD_SEND` / `aibot_send_msg` | 主动发送消息 | ❌ 不支持 | ⚠️ 需 `open_userid` |
| `APP_CMD_RESPONSE` / `aibot_respond_msg` | 回复消息 | ✅ 支持 | ✅ 支持 |

**代码注释**（来源 `gateway/platforms/wecom.py:514`）：
```python
# this chat can fall back to APP_CMD_RESPONSE (required for groups —
# WeCom AI Bots cannot initiate APP_CMD_SEND in group chats).
```

### 报错行为

当尝试使用 `send_message(target="wecom:<chat_id>")` 向群聊主动发送时：
```
WeCom errcode 93006: invalid chatid
```

## 解决方案对比

### 方案 A：接受限制（推荐）

- 企微仅用于**被动响应**：用户发消息 → Bot 回复
- 主动推送（告警、日报、分析成果）走**飞书通道**
- 工作量：零

### 方案 B：REST API 扩展

如果业务确实需要向企微群主动推送：

1. 获取 access_token：
   ```
   GET https://qyapi.weixin.qq.com/cgi-bin/gettoken?corpid=<CORPID>&corpsecret=<SECRET>
   ```

2. 发送消息：
   ```
   POST https://qyapi.weixin.qq.com/cgi-bin/message/send?access_token=<TOKEN>
   {
     "touser": "",
     "toparty": "",
     "totag": "",
     "msgtype": "markdown",
     "agentid": <AGENT_ID>,
     "markdown": {"content": "测试消息"}
   }
   ```

3. 需要封装新的发送工具，绕过 WebSocket 限制

## 当前实测状态（2026-05-26）

- WebSocket 连接：✅ 正常（`wss://openws.work.weixin.qq.com`）
- 消息接收：✅ 正常（DM + 群聊）
- 回复功能：✅ 正常（`APP_CMD_RESPONSE`）
- 主动发送（群聊）：❌ 受限（`APP_CMD_SEND` 报 93006）

## 参考

- 企微开放平台文档：https://developer.work.weixin.qq.com/document/path/90236
- `gateway/platforms/wecom.py` 源码：第 498-515 行（消息接收处理）、第 1240-1320 行（发送逻辑）
