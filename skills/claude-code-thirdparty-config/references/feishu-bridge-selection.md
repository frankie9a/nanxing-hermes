# 飞书桥接方案选型分析（2026-05-30）

## 背景

评估 Codex CLI 飞书桥接方案，重点关注：Codex CLI 持续可用性、桥接可维护性、不对 Codex CLI 能力造成制约。

## 候选方案

| 方案 | claude-to-im-skill | **cc-connect** | feishu-claude-code-bridge | lark-channel-bridge |
|---|---|---|---|---|
| 版本 | v0.1.0 | npm latest | 多fork碎片化 | v0.1.33 |
| 语言 | Node.js + npm依赖链 | **Go 单二进制** | Node.js | Node.js |
| Codex 支持 | ⚠️ 间接(SDK) | ✅ **一级 Agent** | ❌ | ❌ |
| 平台数 | 飞书/Telegram/Discord | **12** (含飞书/DingTalk/Slack/企微/QQ/微信) | 仅飞书 | 仅飞书 |
| Web UI | ❌ | ✅ | ❌ | ❌ |
| 已知坑 | npm路径漂移、TTY依赖 | 待验证 | 无Codex | 无Codex |
| 社区 | 低 | **高**（大量赞助商） | 碎片化 | 低 |

## 结论

**建议切换为 cc-connect**。

核心理由：
1. **Codex CLI 可用性** — cc-connect 将 Codex 列为核心 Agent，claude-to-im 通过 SDK 间接支持，路径漂移风险高（已验证：SDK 期望 `vendor/<triple>/codex/codex` 但实际为 `vendor/<triple>/bin/codex`）
2. **可维护性** — Go 单二进制 vs Node.js + npm 依赖链
3. **能力无制约** — 直连 CLI，不经 SDK，避免 TTY 和路径问题

## 迁移成本

cc-connect 同样支持飞书 Bot（App ID + Secret），现有 CC-Bot-NX02 飞书应用可复用。

## cc-connect 部署概要

### 安装

```bash
# 方案A：GitHub Releases 二进制（推荐）
curl -L -o cc-connect.tar.gz \
  "https://github.com/chenhg5/cc-connect/releases/download/v1.3.2/cc-connect-v1.3.2-linux-amd64.tar.gz"
tar xzf cc-connect.tar.gz && chmod +x cc-connect && sudo mv cc-connect /usr/local/bin/

# 方案B：npm（备用）
npm install -g cc-connect
```

### 下载慢的应对

GitHub Releases 在国内可能极慢（8.5MB 需 10+ 分钟）。应对策略：

1. **wget 断点续传**：`wget -c --timeout=60 -t 3 <url>`
2. **ghproxy 镜像**：`https://ghproxy.net/https://github.com/...`
3. **npm 兜底**：`npm install -g cc-connect`（走 npm CDN）

### 飞书配置

```bash
# 关联已有飞书应用（复用 CC-Bot-NX02 凭证）
cc-connect feishu bind --project my-project --app cli_aa8fe0ab9a399cc3:TrMvlKhxRD3jYg8yfNNvhh2MEMiejQAc

# 或通过 Web UI 配置
cc-connect web
```

### config.toml 参考（飞书 + Codex CLI）

```toml
[[projects]]
name = "nanxing-codex"
admin_from = "老唐的飞书open_id"

[projects.agent]
type = "codex"

[projects.agent.options]
work_dir = "/home/agentuser/projects"
mode = "default"

[[projects.platforms]]
type = "feishu"

[projects.platforms.options]
app_id = "cli_aa8fe0ab9a399cc3"
app_secret = "TrMvlKhxRD3jYg8yfNNvhh2MEMiejQAc"
enable_feishu_card = true
```

### 启动

```bash
cc-connect
# 日志应显示: platform=feishu connected
```

## 飞书应用权限要求

| 权限标识 | 用途 |
|---------|------|
| `contact:user.base:readonly` | 获取用户信息 |
| `im:message.group_at_msg:readonly` | 接收群@消息 |
| `im:message.p2p_msg:readonly` | 接收私聊 |
| `im:message.group_msg` | 读取群消息内容 |
| `im:message:send_as_bot` | 发送回复 |
| `im.message.receive_v1` | 事件订阅 |
| `card.action.trigger` | 交互卡片回调 |

事件订阅方式：长连接（无需公网IP）。

## 待办

- [ ] 部署 cc-connect 验证 Codex CLI 连通性
- [ ] 对比 claude-to-im 与 cc-connect 的 Codex 响应质量
- [ ] 确认后切换
