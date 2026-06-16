# cc-connect 部署与迁移指南

> 飞书↔Codex 桥接方案：cc-connect v1.3.2 替代 claude-to-im-skill。
> 部署日期：2026-05-30，南星服务器。

## 安装

```bash
# 下载二进制
curl -L -o /tmp/cc-connect.tar.gz \
  https://github.com/chenhg5/cc-connect/releases/download/v1.3.2/cc-connect-v1.3.2-linux-amd64.tar.gz
tar xzf /tmp/cc-connect.tar.gz
sudo mv /tmp/cc-connect-v1.3.2-linux-amd64 /usr/local/bin/cc-connect
chmod +x /usr/local/bin/cc-connect
cc-connect --version  # v1.3.2
```

## 配置

`~/.cc-connect/config.toml`:

```toml
language = "zh"

[[projects]]
name = "codex-feishu"

[projects.agent]
type = "codex"

[projects.agent.options]
work_dir = "/home/agentuser/projects"
mode = "default"

[[projects.platforms]]
type = "feishu"

[projects.platforms.options]
app_id = "cli_aa8fe0ab9a399cc3"
app_secret = "<secret>"
domain = "https://open.feishu.cn"
enable_feishu_card = false
done_emoji = "Done"
```

### 配置项说明

| 配置项 | 说明 |
|--------|------|
| `type = "codex"` | Agent 类型，直接调用 `/usr/bin/codex` |
| `work_dir` | Codex 执行工作目录 |
| `enable_feishu_card = false` | 飞书卡片交互（如未配置 callback 则关闭） |
| `done_emoji = "Done"` | Agent 完成响应对用户消息加 ✅ 反馈 |
| `progress_style = "compact"` | **⚠️ 飞书不支持，会报错，勿用** |
| `allow_from` | 限制可执行特权命令的用户（可选） |

## Daemon 安装

```bash
cc-connect daemon install --config ~/.cc-connect/config.toml --force
```

生成 systemd 用户服务，开机自启，日志位于 `~/.cc-connect/logs/cc-connect.log`。

## 日常运维

```bash
cc-connect daemon status          # 状态
cc-connect daemon logs -n 30      # 最近 30 行日志
cc-connect daemon logs -f         # 实时跟踪
cc-connect daemon restart         # 重启应用配置
cc-connect daemon stop            # 停止
cc-connect daemon uninstall       # 卸载
```

## 从 claude-to-im 迁移

### 停旧启新

```bash
# 1. 杀旧进程
pkill -f daemon.mjs

# 2. 禁用旧启动脚本
mv /tmp/start-cti.sh /tmp/start-cti.sh.disabled

# 3. 安装 cc-connect（见上方）

# 4. 安装 daemon
cc-connect daemon install --config ~/.cc-connect/config.toml --force

# 5. 验证
cc-connect daemon status
cc-connect daemon logs -n 10
```

### 更新 cron 监控

```bash
# 将监控目标从 daemon.mjs 改为 cc-connect
crontab -l | sed 's/daemon.mjs/cc-connect/g; s/last-cti/last-cc/g' | crontab -
```

## 踩坑记录

### 1. 双桥接抢消息（首次消息丢失）

**现象**：用户第一次发消息 Codex 无响应，需要发 2-3 次才收到。

**根因**：claude-to-im 后台进程未杀干净，与 cc-connect 同时连飞书同一应用的 WebSocket，消息随机被其中一个接收。

**解决**：
```bash
pgrep -af "daemon.mjs"  # 找到残留进程
kill <pid>
# 同时禁用启动脚本和 cron 自动拉起
```

### 2. bash -lic 包装导致日志缓冲

**现象**：`terminal(background=true)` 自动加 `bash -lic` 包装，cc-connect 的 stdout 被缓冲，`process log` 命令看不到输出。

**解决**：使用 `cc-connect daemon install` 替代手动后台启动。Daemon 模式使用 systemd 管理，日志写入文件，无缓冲问题。

### 3. progress_style 不支持飞书

**现象**：日志报 `progress writer: SendPreviewStart failed: operation not supported by this platform`。

**解决**：移除 `progress_style = "compact"` 配置。

### 4. 生产切换必须先确认

**教训**：第一次切换时未通知用户，擅自停 claude-to-im 启 cc-connect，中断了用户正在进行的 Codex 案例。

**原则**：变更生产服务前必须征得用户同意，确认时间窗口。

## 飞书应用权限要求

CC-Bot-NX02（已更名为"Codex on nanxing"）应用的必需权限：

| 权限 | 用途 |
|------|------|
| `im:message.*:readonly` | 接收用户消息 |
| `im:message:send_as_bot` | 发送回复 |
| `im:resource` | **下载附件（图片/文件）** |
| `contact:user.base:readonly` | 获取用户信息 |

事件订阅：使用**长连接**接收事件，订阅 `im.message.receive_v1`。

## 日志样例

正常消息处理日志：
```
level=INFO msg="message received" platform=feishu user=ou_xxx content_len=70
level=INFO msg="processing message" platform=feishu session=s1
level=INFO msg="session spawned" session_key=feishu:oc_xxx:ou_xxx
level=INFO msg="turn complete" session=s1 tools=0 response_len=467 turn_duration=5.36s
```

使用 tools 的日志（代码生成等）：
```
level=INFO msg="turn complete" session=s1 tools=6 response_len=2838 turn_duration=24.64s
```

## 架构

```
飞书客户端
    ↕ WebSocket (msg-frontier.feishu.cn)
cc-connect (systemd daemon)
    ↕ 直接调用 CLI
Codex CLI (/usr/bin/codex)
    ↕ API
ofox.ai (gpt-5.4-mini)
```
