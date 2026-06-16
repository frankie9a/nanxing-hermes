# Codex 飞书服务管理（南星服务器）

Codex CLI 通过 cc-connect 桥接到飞书，调用火山引擎 DeepSeek 模型。南星作为运维节点管理火山代理和健康监控。

## 一、架构

```
飞书 ↔ cc-connect(systemd) ↔ Codex CLI ↔ volc_proxy(systemd, :8791) ↔ 火山引擎
                                                    ↑
                                              南星运维管理
```

## 二、volc_proxy 火山引擎过滤代理

### 功能
- 转发 Codex CLI 的 `/v1/responses` 请求 → 火山引擎 `/api/v3/responses`
- **无条件补 `status: 'completed'`** 到所有 list 型 input items（火山 /v3/responses 要求）
- 移除火山不支持的字段：`external_web_access`、`client_metadata`
- 过滤不兼容的工具类型：`external_web_access`、`web_search_preview`、`namespace`

### systemd 配置
```ini
# ~/.config/systemd/user/volc-proxy.service
[Unit]
Description=Volcano Engine DeepSeek Proxy for Codex CLI
After=network-online.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 /home/agentuser/.codex/volc_proxy.py
WorkingDirectory=/home/agentuser/.codex
Environment=VOLC_PROXY_DEBUG=0
Environment=VOLC_PROXY_PORT=8791
Restart=always
RestartSec=3
KillMode=mixed
TimeoutStopSec=5

[Install]
WantedBy=default.target
```

### 管理命令
```bash
systemctl --user status volc-proxy    # 状态
systemctl --user restart volc-proxy   # 重启（改代码后）
journalctl --user -u volc-proxy -f    # 日志
```

### 版本演进
| 版本 | 关键变更 |
|------|----------|
| 初版 | 单线程 + bash 裸进程，debug 日志泄露全部请求体 |
| 修复1 | 加 status 补丁（仅 `previous_response_id` 时触发） |
| 修复2 | 改为**无条件**补 status（火山升级后新会话也要求） |
| **当前** | systemd + 多线程(ThreadingMixIn) + debug 按需开关 |

### 常见错误诊断
```
MissingParameter: input.status
→ 火山 /v3/responses 升级，代理需无条件补 status。检查代码第53行。
```

## 三、健康监控

### cron job
- ID: `f59db351107e`
- 频率: 每 30 分钟
- 模式: no_agent watchdog（健康时静默，异常时推送飞书告警）
- 脚本: `~/.hermes/scripts/codex-health-check.py`

### 检查项
1. volc-proxy systemd 是否 active
2. cc-connect systemd 是否 active
3. 端口 8791 是否监听
4. 代理实际连通（发 real API 请求到火山引擎验证）

### 后续降频
正常运行一周无异常后，可降至每 2 小时。

## 四、Codex CLI 沙箱限制

Codex CLI 在飞书模式下（通过 cc-connect）运行在 **read-only 沙箱**中：
- ❌ 不能执行 `systemctl`、`mv`、`cp`、文件写入
- ✅ 可以读取文件、搜索内容、分析代码
- **运维操作（文件修改、服务重启）必须由南星终端执行**

## 五、Codex Token 节省配置

### cc-connect config.toml 追加项
```toml
[projects.platforms.options]
tool_messages = false       # 关闭工具进度卡片
thinking_messages = false   # 关闭思考过程卡片
progress_style = "compact"  # 进度合并为单条流式消息
```

效果：复杂任务（5+ 工具链）省 ~73% token，简单问答省 5-10%。

### Skills 精简
28 个 skill → 13 核心。15 个低频归档至：
- `~/.codex/skills/.archived/`
- `~/.agents/skills/.archived/`

### Profile 管理
- `~/.codex/profiles/daily.toml` — flash 模型（已废弃，全部统一 pro）
- `~/.codex/profiles/work.toml` — pro 模型（当前在用）
- `~/.codex/switch-profile.sh` — 一键切换（需手动重启 cc-connect）

**当前决策**：全部用 pro（flash 省钱太少，切换体验太差）。
