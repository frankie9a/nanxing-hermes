# 星火僵死根因分析（2026-06-14）

## 症状

星火 (Codex CLI v0.139) 通过 `codex exec` 执行调研任务时，约 40 分钟后 CPU→0%，无网络活动，无输出，完全僵死不报错。

## 根因链

```
DeepSeek API 处理长文本+多轮搜索时挂起（不返回也不报错）
  → Moon Bridge 作为代理无 HTTP 超时配置（Go 默认 http.Client 超时=0 即无限等）
  → Codex CLI 从 Moon Bridge 读响应，也无限等待
  → 双层无超时保护 → 僵死
```

## 诊断四件套

1. `ps aux | grep codex` — 确认进程存在但 CPU 0%
2. `journalctl -u moon-bridge --since "..." --until "..."` — 确认代理层存活且处理其他请求
3. `dmesg | grep -i oom` — 排除 OOM killer
4. `lsof -p <pid> | grep TCP` — 检查残留 TCP 连接

## 修复（三层防线）

### ① 治本 — Moon Bridge systemd 强化

`/etc/systemd/system/moon-bridge.service`:
```ini
Restart=always
RestartSec=15           # 5→15s，给旧进程释放端口时间
TimeoutStopSec=30       # 新增，强制杀端口占用
TimeoutStartSec=30      # 新增，启动超时兜底
```

**注意**：Moon Bridge config.yml **不支持 `timeout` 配置项**（Go HTTP 客户端硬编码无超时）。

### ② 治标 — cg/ck 命令层 timeout 兜底

```bash
# ~/.local/bin/cg 和 ~/.local/bin/ck
exec timeout 600 codex exec ... "$@"
```

### ③ 防御 — stdin 管道传 prompt

**禁止**命令行参数方式：`codex exec "$(cat task.txt)"` → 挂起。
**正确**：`codex exec < /tmp/task.txt`

## 验证

```bash
systemctl restart moon-bridge
systemctl status moon-bridge | grep Active
curl -s -X POST http://127.0.0.1:8790/v1/responses \
  -d '{"model":"deepseek-v4-pro","input":"hi","max_output_tokens":10}'
```
