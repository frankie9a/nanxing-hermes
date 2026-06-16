# Codex CLI "Reading prompt from stdin" 诊断记录（2026-05-30）

## 现象

claude-to-im bridge 调用 Codex CLI 报错：

```
Error: Codex Exec exited with code 1: Reading prompt from stdin...
```

## 错误诊断过程（4 轮失败）

| 轮次 | 尝试 | 结果 |
|---|---|---|
| 1 | 用 `script -q -c` 包装 `/usr/bin/codex` | 无效 — SDK 走 npm vendor 路径 |
| 2 | 恢复 `/usr/bin/codex`，在 vendor 路径部署 `script` 包装器 | 无效 |
| 3 | 用 `script -q -c` 包装 `cti-daemon` 的启动命令 | 无效 — systemd 的 spawn 子进程不继承 PTY |
| 4 | 用 Python `pty.fork()` 包装 vendor ELF 二进制 | 无效 |

## 根因

**不是 TTY 问题，是 `~/.codex/config.toml` 残留了火山代理配置：**

```toml
model_provider = "volc"
base_url = "http://127.0.0.1:8791"  # ← 代理已停！
```

Codex CLI 尝试连接 `127.0.0.1:8791` 失败，多次重连后退出码 1。

此前为测试火山引擎 DeepSeek 部署了 `volc_proxy.py` 并修改了配置，代理停止后**未恢复配置**。

## 正确诊断流程

```bash
# 1. 先查 config.toml
cat ~/.codex/config.toml
# 确认 base_url 指向活着的服务

# 2. 直接模拟 SDK 调用
echo "hi" | timeout 15 /path/to/codex exec --experimental-json \
  --skip-git-repo-check --cd /home/agentuser/projects 2>&1
# 看到具体网络错误 — 127.0.0.1:8791 不可达

# 3. 恢复配置
cat > ~/.codex/config.toml << 'EOF'
model_provider = "ofoxai"
model = "gpt-5.4-mini"
...
EOF

# 4. 重启 daemon
sudo systemctl restart cti-daemon
```

## 教训

1. **"Reading prompt from stdin" 不是错误原因**，是 codex 二进制接收管道输入时的正常状态消息
2. **先排查 config，再考虑 TTY**。错误关键字 "stdin" 有误导性
3. **测试完任何配置变更必须恢复原状**。残留的死代理配置导致 4 轮无效调试
4. **不要迭代换方案猜测**。先看实际网络错误（模拟 SDK 调用），再针对性修复
