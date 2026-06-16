# CG/CK 快捷命令：VS Code SSH 零参数调用 Codex/Claude

## 场景

在微光（或任何远程开发服务器）上同时部署了 Codex CLI 和 Claude Code，通过 VS Code SSH 访问。需要两个零参数快捷命令避免每次记 provider/model/config。

## 命令

| 快捷键 | 实际执行 | 模型 | 用途 |
|--------|----------|------|------|
| `cg` | `echo "$*" \| codex exec` | DeepSeek V4 Pro (moon-bridge) | 快速改代码/修bug |
| `ck` | `claude "$*"` | Claude (直连 Anthropic) | 深度推理/架构审查 |

## 部署

```bash
cat >> /root/.bashrc << 'EOF'
# === AI 快捷命令 ===
cg() {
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
EOF
```

## 智能特性

- `cg` 检测当前目录没有 `.git` → 自动 `git init` 临时仓库 → 执行完自动清理，零痕迹
- `ck` 直接透传所有参数给 `claude`

## 使用方式

```bash
# VS Code SSH 进入微光后，任意目录
cg "给这段代码加错误处理"
ck "review 这个函数的线程安全性"
```

## 注意事项

- `cc` 已被 C 编译器占用，改用 `ck`
- Codex 需要 moon-bridge 在 `127.0.0.1:8790` 运行
- Codex config 需要 `wire_api = "responses"`（v0.139+）
