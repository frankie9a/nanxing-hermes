# 微光双 Agent 环境：Codex + Claude Code

## 部署时间
2026-06-11

## 架构

```
微光服务器 (101.32.247.135)
├── /usr/local/bin/codex   → Codex CLI v0.139
├── /usr/local/bin/claude  → Claude Code
├── moon-bridge :8790      → DeepSeek API 转接
│
├── cg → codex exec (DeepSeek, 便宜)
└── ck → claude      (Anthropic, 深度推理)
```

## Shell 快捷命令（/root/.bashrc）

```bash
cg() {
    # Codex (DeepSeek) — 自动处理 git repo
    if ! git rev-parse --git-dir >/dev/null 2>&1; then
        git init -q . 2>/dev/null
        git config user.email "cg@local" 2>/dev/null
        git config user.name "cg" 2>/dev/null
        local _tmpgit=1
    fi
    echo "$*" | codex exec
    [ -n "$_tmpgit" ] && rm -rf .git 2>/dev/null
}

ck() {
    claude "$*"
}
```

### 关键设计：
- **`cg` 自动 git-init**：Codex CLI 要求 git repo，`cg` 检测到无 `.git` 时自动临时创建，执行完自动清理
- **管道传参**：`echo "$*" | codex exec` 而非 `codex exec "$*"`，避免 stdin 等待问题
- **`ck` 直通**：Claude Code 无 git 要求，直接透传

## Codex 配置（/root/.codex/config.toml）

```toml
model_provider = "deepseek"
model = "deepseek-v4-pro"
model_reasoning_effort = "medium"
network_access = "enabled"
disable_response_storage = true

[model_providers.deepseek]
name = "DeepSeek (Moon Bridge)"
base_url = "http://127.0.0.1:8790/v1"
wire_api = "responses"
api_key = "noop"
```

## Moon Bridge 守护

- 守护脚本：`/root/.hermes/scripts/moon-bridge-watchdog.sh`
- crontab：`*/2 * * * * /root/.hermes/scripts/moon-bridge-watchdog.sh`

## 已知问题

- Codex reasoning 日志噪音（`ReasoningSummaryDelta without active item`），不影响功能，源于 Moon Bridge 的 reasoning summary 事件顺序与 Codex 预期不完全匹配

## 使用建议

| 场景 | 用 `cg` (Codex/DeepSeek) | 用 `ck` (Claude) |
|------|--------------------------|-------------------|
| 快速改代码/修bug | ✅ 便宜够用 | ❌ |
| 架构分析/代码审查 | ❌ 推理深度不够 | ✅ 强项 |
| 批量文件操作 | ✅ 工具链丰富 | 一般 |
| 先探路不确定时 | ✅ 成本低 | 发现不够再切 |
| Claude review Codex | — | ✅ `ck "审查刚才的改动"` |
