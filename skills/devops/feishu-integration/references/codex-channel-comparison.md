# Codex CLI 连接渠道对比框架

## 背景

老唐通过多个渠道连接到 Codex CLI 服务：

| 渠道 | 位置 | 软件 | 模型 |
|------|------|------|------|
| VS Code Remote SSH | 南星服务器 | Codex CLI v0.137.0 | DeepSeek V4 Pro |
| 飞书 CC-Connect | 南星服务器 | cc-connect + Codex headless | DeepSeek V4 Pro |
| 微光 Claude Code | 微光服务器 | Claude Code CLI v2.1.168 | MiniMax-M3 |

## 对比维度

### 1. 效率

| 场景 | 推荐渠道 | 原因 |
|------|----------|------|
| 写代码/改配置 | VS Code SSH | 即时响应，直接编辑，diff 确认 |
| 快速提问/查状态 | VS Code SSH | 无需切换应用，TUI 内完成 |
| 手机/外出时 | 飞书 CC-Connect | 不用开电脑，但慢 |
| 深度分析/长文档 | 微光 Claude Code | Claude 逻辑链更长，适合复杂推理 |

### 2. 约束

| 约束 | VS Code SSH | 飞书 CC-Connect | 微光 Claude |
|------|-------------|-----------------|-------------|
| 网络要求 | 需 SSH 连通南星 | 只需飞书在线 | 需微光服务器在线 |
| 代码执行 | 直接执行 | 需手动复制到 VS Code | 直接执行 |
| 文件监控 | VS Code 实时同步 | 无 | 终端实时 |
| Token 消耗 | 正常 | 更高（消息轮询开销） | 正常 |
| 并发 | 单会话 | 单会话（60min reset） | 单会话 |

### 3. 能力

- VS Code SSH + Codex：适合项目执行——改代码、跑脚本、配环境
- 飞书 CC-Connect：适合轻量通知——查状态、简单指令、不在电脑前
- 微光 Claude Code：适合深度分析——架构设计、方案评估、长文档理解

## 关键结论

飞书 CC-Connect 当前定位：

| 方面 | 评估 |
|------|------|
| 比 VS Code SSH | 慢（40s/轮 vs 即时），功能弱（无代码编辑、无高亮） |
| 比微光 Claude | 模型能力弱（DeepSeek vs Claude），不适合深度分析 |
| 唯一优势 | 不用开电脑——但老唐主要工作场景是编程，必须开 VS Code |

建议：
1. 主力：VS Code Remote SSH → Codex CLI（南星）
2. 深度分析：微光 Claude Code Desktop/CLI
3. 飞书 CC-Connect：保留但降级为"外出应急"渠道，或考虑停用释放资源

## 资源占用

| 渠道 | 进程 | RSS | 备注 |
|------|------|-----|------|
| VS Code SSH | vscode-server + Codex | ~200MB | 按需启动 |
| 飞书 CC-Connect | cc-connect daemon | ~10MB | 常驻 |
| volc_proxy | Python proxy | ~25MB | 常驻 |

## 诊断命令

```bash
# 查看 Codex 进程
ps aux | grep codex | grep -v grep

# 查看 cc-connect
ps aux | grep cc-connect | grep -v grep

# 查看端口
ss -tlnp | grep -E "40535|96180"

# 查看 volc_proxy
curl -s http://127.0.0.1:8791/v1/models | head -5
```
