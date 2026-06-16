---
name: hermes-gateway-diagnosis
description: Diagnose and repair Hermes Agent gateway failures — version-aware, platform-agnostic, and resilient to PID conflicts, missing configs, or silent startup failures.
version: 1.1.0
author: Hermes Agent
tags: [gateway, diagnosis, repair, devops, feishu, wecom, telegram, systemd, nohup]
---

# Hermes Gateway Diagnosis & Repair

A battle-tested, version-aware protocol for diagnosing and fixing `hermes gateway` failures — whether it won’t start, won’t bind port 8000, crashes silently, or ignores messages.

## 🎯 When to Use This Skill

- `hermes gateway` fails to listen on `:8000` (or custom port)  
- Messages sent to Telegram/Feishu/WeCom receive no response  
- `hermes gateway status` shows `inactive` or `failed`  
- `ps aux | grep gateway` shows no process, or shows `defunct`/`Z` state  
- Logs (`/var/log/hermes.log`, `~/.hermes/logs/gateway.log`) contain no errors — or only `Gateway already running`  
- You’ve upgraded Hermes and gateway behavior changed  

> ⚠️ **Critical Insight**: Hermes gateway *requires at least one platform to be configured* (`feishu:`, `wecom:`, `telegram:` etc.). If zero platforms are configured, `hermes gateway run` starts and exits silently — **no error, no log, no port binding**. This is the #1 cause of "ghost failure".

## 🧭 Diagnosis Protocol (Always in This Order)

## 🚨 Gateway Process Not Starting

When `hermes gateway run` returns no banner, no logs, or silently exits — or when `systemctl --user is-active hermes-gateway` says `active` but no messages are processed — the gateway process itself is failing to initialize. This is distinct from connectivity issues. Do NOT attempt YAML patching, fallback reordering, or environment variable injection. These assume the gateway is running and reading config — which it is not.

### ✅ Step 1: Verify Provider via CLI (Atomic Escape Hatch)

The `hermes chat` command bypasses *all* gateway initialization and uses the same provider logic directly:

```bash
hermes chat -q 'test' --provider deepseek-chat --model deepseek-v4-flash --timeout 25
```

- ✅ If this returns a response (e.g., `"你好！😊"`), the provider is configured correctly and working.
- ❌ If it fails, the issue is with the provider (Key, endpoint, model name) — not the gateway.
- 🔑 This is the *only* reliable way to validate a provider when the gateway won’t start.

### ✅ Step 2: Kill & Restart with Verbose Logging

Force a clean restart and capture why it fails:

```bash
pkill -9 -f 'hermes.*gateway' 2>/dev/null && \
hermes gateway run --replace --verbose
```

- Look for `INFO gateway.run: ✓ <platform> connected` or `ERROR` lines in the output.
- If it exits silently, check `/var/log/hermes.log` for stack traces.

### 1. ✅ Confirm Hermes Version & Mode

```bash
hermes --version  # e.g., "v0.10.0 (2026.4.16)" or "v0.14.0 (2026.5.16)"
hermes gateway --help | head -15  # Read the *actual* CLI help — not memory, not docs
```

- ✅ If `--help` shows `run` as the *only* foreground command → use `hermes gateway run --replace` (v0.10.0+).  
- ❌ Never assume `--host --port` — v0.10.0 binds `0.0.0.0:8000` by default.  
- ⚠️ **v0.14 critical change**: `fallback_providers:` (list) was replaced by `fallback_model:` (single object). If your config still uses `fallback_providers`, fallback will fail with `No LLM provider configured`. See `hermes-production-ops/references/hermes-version-compatibility.md` for migration guide.

### 2. ✅ Audit Platform Configuration

```bash
hermes gateway list  # Should show ≥1 platform with ✓
grep -A 10 'feishu\|wecom\|telegram' ~/.hermes/config.yaml
```

- ✅ If no platform appears → `hermes gateway setup` is mandatory before any restart.  
- ✅ If platform exists but has `enabled: false` or missing credentials → fix config first.  

### 3. ✅ Kill & Clean (PID Conflict Resolution)

```bash
pkill -9 -f 'hermes.*gateway'  # Kill all gateway processes
pkill -9 -f 'python.*hermes'   # Kill any orphaned Python workers
rm -f /root/.hermes/*.pid /tmp/hermes* /run/hermes*  # Remove stale PID files & sockets
chmod 777 /tmp  # Ensure tmp is writable (required by v0.10.0+)
```

> 💡 Why `--replace` is non-negotiable: `hermes gateway run` refuses to start if another gateway PID exists. `--replace` auto-kills and rebinds.

### 4. ✅ Start & Verify Binding

```bash
hermes gateway run --replace  # Foreground (v0.10.0+) — watch for "Starting..." banner
# In another terminal:
ss -tlnp | grep ':8000'  # Must show hermes process
```

- ✅ If port appears → gateway is healthy. Proceed to message test.  
- ❌ If port missing → check logs *immediately*: `tail -n 30 /var/log/hermes.log`.  

### 5. ✅ Test Message Flow

- Send `hello` via your platform (e.g., Feishu DM).  
- Check `~/.hermes/logs/gateway.log` for `Received message from feishu` and `Sending response`.  
- If no log lines → platform config is still invalid or webhook URL unreachable.  

## 🚫 Pitfalls (Learned the Hard Way)

| Pitfall | Why It Happens | Fix |
|---------|----------------|-----|
| **Over-engineering config when gateway won't start** | User explicitly instructed: "我不是程序员啊", "最基本的，这个gway要启动啊". When `hermes gateway run` fails to launch, all YAML edits, fallback reordering, and env var injection are noise. They assume the gateway is running and reading config — which it is not. | ✅ Use `hermes chat --provider <X> -q 'test'` as the *first and only* diagnostic step. If it works, the provider is valid — the problem is gateway initialization, not config. |
| **Gateway auto-restarts under systemd with no visible error** | systemd sends SIGTERM (`signal=SIGTERM under_systemd=yes`) and `Restart=on-failure` immediately spawns a new PID. The cause is NOT OOM (check `dmesg` to confirm). Common triggers: (a) `ExecReload=/bin/kill -USR1` misfire, (b) systemd resource limit hit, (c) external script sends SIGTERM, (d) gateway internal health check self-exit. | **Diagnosis**: `systemctl show <service> --property=Result,ExecMainStatus,StatusText` + `journalctl -u <service>` for SIGTERM context. **Monitor**: Deploy `/tmp/hermes-watchdog.sh` cron to log PID changes with timestamps and loadavg. **Eliminate**: Check for `pkill -f hermes` in cron/timers, Tirith audit logs (`~/.local/share/tirith/log.jsonl`), or conf-watcher scripts. |
| **`--replace` loop: two systemd services fighting each other** | Two systemd services exist: one system-level AND one user-level. Both use `ExecStart=... gateway run --replace`. They ping-pong: Service A starts → `--replace` kills B → B's `Restart=always` respawns → B's `--replace` kills A → repeat every ~5 min. | **Detect**: `systemctl list-units --type=service | grep hermes` AND `systemctl --user list-units --type=service | grep hermes`. **Fix**: Disable the redundant service, keep only one. |
| **Config-guard cron restores stale golden config** | A config-guard cron detects YAML drift and auto-restores from golden backup. If golden backup was made before a fix (e.g. disabling a problematic platform like weixin), the cron reverts the fix. Gateway starts crashing again, and the root cause looks like "the fix didn't work" when it was undone. | **Detect**: `crontab -l | grep config-guard`. **Fix**: **(1)** Remove/disable config-guard cron. **(2)** Update golden config AFTER every verified config change. **(3)** Always verify fix persistency by checking config after 5 min (one cron tick). |
| **Gateway watchdog cron conflicts with systemd service** | A cron-based watchdog script (e.g., `gateway-watchdog.sh` every 5 min) uses `nohup hermes gateway run --replace &` to start the gateway. Simultaneously, a systemd service (`hermes-gateway.service`) also manages the gateway with `Restart=always`. The cron-started process occupies Feishu/WeChat tokens. The systemd instance starts, detects token conflict, exits cleanly (status=0), systemd restarts it (`Restart=always`), creating a **restart storm**. Restart counter climbs (23+ in hours). Log signature: `ERROR gateway.platforms.feishu: [Feishu] Another local Hermes gateway is already using this Feishu app_id (PID <cron-started-pid>)` followed by `WARNING gateway.run: ✗ feishu failed to connect`. | **Detect**: `crontab -l | grep gateway-watchdog` AND `systemctl --user status hermes-gateway.service` showing `activating (auto-restart)`. **Fix (v2 watchdog)**: Replace `nohup hermes gateway run --replace &` with `systemctl --user restart hermes-gateway.service`. This eliminates dual-process conflicts by routing all lifecycle through systemd. **Verify**: After fix, `journalctl --user -u hermes-gateway.service | grep -c "token already in use"` → must be 0. Restart counter must stop climbing. |
| **Platform rate-limiting triggers gateway exit → restart loop** | A platform adapter (e.g., weixin/wecom) hits rate limiting from the upstream API. After exhausting internal retries (4× in current code), the adapter treats the failure as fatal → `process.exit(1)`. systemd (Restart=always) restarts the gateway. The cycle repeats every few minutes because the rate limit cooldown never clears. Restart counter climbs steadily (20+ in 6h). Log signature: `ERROR gateway.platforms.weixin: [Weixin] send failed … rate limited` immediately followed by `WARNING gateway.run: Shutdown context: signal=SIGTERM`. The exit code is always 1. | **Diagnose**: `journalctl --user -u hermes-gateway.service --no-pager | grep -B3 "Shutdown context"` — look for platform ERROR lines just above each shutdown. Count: `journalctl … | grep -c "rate limited"`. **Fix**: If the platform is auxiliary, disable it: set `enabled: false` in config (under `display.platforms.<name>`), then `systemctl --user restart hermes-gateway.service`. Verify stability: uptime stops resetting, restart counter flatlines. **Prevention**: Only enable platforms that are actively needed. An unused platform with broken/suspended credentials will crash the gateway, not silently degrade. |\n| **WeChat/iLink rate limiting crashes gateway** | WeChat platform sends to user `o9cq808v`, iLink 限流 → 4 retries fail → gateway exits with code=1 → systemd restarts (RestartSec=5 + RestartSteps=5). 24h 内 135 次限流触发，counter 达 20。非 OOM（dmesg 无记录）。 | **Diagnosis**: `journalctl --user -u hermes-gateway.service | grep -c "rate limited"` → if >10/day, WeChat is the trigger. **Fix**: disable weixin platform if not needed: `config.yaml → display.platforms.weixin.enabled: false` + restart gateway. **Verify**: `journalctl --user -u hermes-gateway.service --since "10min ago" | grep -c "Shutdown context"` → should be 0. |
| **state.db 积压消息在配置禁用后继续触发重启** | 即使 config.yaml 中 `weixin.enabled: false`，`state.db` 中积压的微信会话/待发消息仍在 gateway 启动后持续重试发送 → 触发 rate limit → gateway crash。仅改配置不够，必须清数据库。 | **Diagnosis**: 配置禁用平台后仍出现 `rate limited for o9cq808v` 日志。**Fix**: `systemctl stop hermes.service; rm -f /root/.hermes/state.db*; systemctl start hermes.service`。注意：清 state.db 会丢失会话历史，先备份 `cp -r /root/.hermes/state.db* /root/.hermes/backups/`。**Verify**: 等 5 分钟，`tail -f /root/.hermes/logs/errors.log | grep -c "rate limited"` → 0。 |
| **双 Golden Config 路径陷阱** | config-guard.py 读取的 golden 路径是 `/root/.hermes/backups/golden-config.yaml`，但习惯性备份位置是 `/root/.hermes/config.yaml.golden`。更新错误的 golden 文件 → config-guard 仍检测到漂移 → 回滚旧配置 → 重启风暴。 | **Diagnosis**: `grep GOLDEN /root/.hermes/scripts/config-guard.py` 确认实际路径。**Fix**: 每次修改 config 后同时更新两个路径。**Prevention**: 直接删除 config-guard cron，不再依赖 golden 自动恢复。 |\n| **v0.16 平台自动发现：改 config.yaml 无法禁用平台** | Hermes v0.16 通过扫描凭据目录（如 `/root/.hermes/weixin/accounts/*.json`）+ `.env` 环境变量自动发现消息平台。仅修改 `config.yaml` 删除平台引用 → Hermes 仍从目录/.env 发现凭据 → 连接平台 → rate limit → 重启循环。删目录后如 .env 仍有凭据 → Hermes 自动重建目录。同时 config-guard 检测到 config 漂移 → 从 golden 恢复旧配置（含平台引用）。**三层互保，任一未处理即复发**。 | **Diagnosis**: `ls -laR /root/.hermes/weixin/` + `grep -i weixin /root/.hermes/.env` + `ls /root/.hermes/scripts/config-guard.py`。**Fix（三步必须同时执行）**: (1) `rm -rf /root/.hermes/weixin/` 删凭据目录，(2) `sed -i '/^WEIXIN_/d' /root/.hermes/.env` 清 .env 凭据，(3) `mv config-guard.py config-guard.py.disabled` 禁自动回滚。**Verify（关键）**: 重启后等 5 秒，`ls /root/.hermes/weixin/` 必须为空（未被 .env 重建），`journalctl -u hermes --since '1 min ago' | grep -i weixin` 必须为空。详见 `references/v0.16-platform-auto-discovery.md`。 |
| **systemd `Restart=always` + `--replace` 无限重启循环 (#32951)** | 官方已知 bug: GitHub [#32951](https://github.com/NousResearch/hermes-agent/issues/32951) (2026-05-27, open)。`Restart=always` 将 `--replace` 的 SIGTERM 误判为重启信号 → 新旧进程竞争 → 每 5-10 分钟循环。日志签名: `asyncio.run.returned success=false` + `gateway.exit_nonzero`。累积 2127 次重启（微光 2026-06-09 实测）。 | **Diagnosis**: `systemctl show <svc> -p Restart` 确认是否 `always`。**Fix**: (1) 旁路 systemd：`systemctl mask <svc>` + 用 watchdog 脚本直接 `nohup hermes gateway run &`，(2) 或改为 `Restart=on-failure` + 移除 `--replace`。**Watchdog 脚本**: 见 `scripts/hermes-watchdog-simple.sh`。**参考**: `references/systemd-restart-loop-32951.md`。 |
| **`pkill -f hermes` 在远程 SSH 命令中炸断连接** | SSH 远程命令字符串包含 "hermes" → `pkill -f hermes` 匹配到 SSH 进程自身 → 连接断开 (exit 255)。 | **Fix**: 使用 `for pid in $(pgrep -f "hermes_env.*gateway"); do kill -9 $pid; done`；或先用 `systemctl stop` 再清残留。禁止在 SSH 远程命令中使用 `pkill -f hermes`。 |
| **Missing `title_generation.provider: none` trap** | Setting `provider: none` causes every session title generation to fail with `Provider 'none' is set but no API key was found`. This is log noise, not a restart cause, but obscures real issues. | Fix: `provider: auto` (or specify a real provider). Verify: `grep 'title_generation' ~/.hermes/config.yaml`. |
| **`--provider` flag unsupported in v0.10.0** | `hermes gateway run --provider X` fails with `unrecognized arguments`. v0.10.0 only supports `HERMES_DEFAULT_PROVIDER=X` env override or `default_provider:` in config.yaml. | Use `HERMES_DEFAULT_PROVIDER=X hermes gateway run --replace`, or edit `config.yaml`'s top-level `default_provider:` field. |
| **v0.14 `fallback_model` 键名被误写为 `fallback_providers`** | v0.14 丢弃了 `fallback_providers` 列表格式，改用 `fallback_model` 对象格式。但旧 skills 仍在教写 `fallback_providers`，导致配置写错后报 `No LLM provider configured`。 | 确认 `hermes --version`，使用正确的键名：v0.14 用 `fallback_model: {provider: x, model: y}`，v0.13 用 `fallback_providers: [{provider: x, model: y}]`。更新过时 skills：`grep -r 'fallback_providers' /root/.hermes/skills/` 如有结果必须修复。详见 `hermes-production-ops/references/hermes-version-compatibility.md`。 |
| **`fallback_providers` order ignored silently** | If `fallback_providers:` list is misindented or placed too far down `config.yaml`, v0.10.0 may skip it entirely and fall back to hardcoded defaults (e.g., `qwen-plus`). | Reorder via `scripts/fix-fallback-order.sh`; verify with `grep -A 5 'fallback_providers:' config.yaml`. |
| **`api_key_env` not loaded by gateway process** | Gateway started via systemd, nohup, or hermes-restarter does NOT inherit shell env vars from `.bashrc` or `.env`. `api_key_env: BAILIAN_API_KEY` silently fails even when the key exists in `.env`. | **Diagnostic**: `cat /proc/$(pgrep -f 'hermes.*gateway')/environ | tr '\0' '\n' | grep BAILIAN` — if empty, env not loaded. **Fix**: Replace `api_key_env: X` with direct `api_key: sk-xxx` in config.yaml. |
| **API key redaction trap during cross-server edits** | When reading `env | grep KEY` on local server, system redacts the value to `***`. Writing this `***` or a hardcoded fake key to remote config causes 401, even though curl works. | **Prevention**: Never use `env`/`os.environ` to read keys for remote config. Read from `.env` file directly: `grep '^KEY=' .env | cut -d= -f2-`. **Verify**: Check `api_key` value in remote config is not `***` and length > 20. |
| **SSH to Singapore server times out** | Weiguang server (腾讯云新加坡) has unstable international routing. Interactive commands fail mid-session. | Use retry loops: `for i in $(seq 1 10); do ssh -o ConnectTimeout=8 root@101.32.247.135 "cmd" && break; sleep 5; done`. For batch fixes, write script locally then scp/execute. |
| **Codex CLI 404 via volc_proxy** | Codex CLI v0.135.0 uses OpenAI Responses API (`/responses`), but volcano engine only supports Chat Completions API (`/v3/chat/completions`). `volc_proxy.py` must map paths and convert request/response formats. | **Fix**: Update `volc_proxy.py` to handle `/responses` → `/v3/chat/completions` mapping and format conversion. See `references/codex-cli-volc-proxy-setup.md` in `hermes-config-change-workflow` skill for complete implementation. **Verify**: `curl -s http://127.0.0.1:8791/v1/responses -H "Authorization: Bearer $ARK_API_KEY" -d '{"model":"deepseek-v4-pro-260425","input":[{"role":"user","content":"hi"}]}'` |
| **`default_provider:` must be in first 5 lines** | v0.10.0's YAML parser ignores `default_provider:` if it appears after line 10. No error — just silent fallback to first provider in `providers:` block. | Always place `default_provider:` on line 1–5; use `sed -i '1s/^/default_provider: X\n/' config.yaml` for safety. |

## 📚 References

- `references/dual-systemd-service-conflict.md` (in `hermes-server-ops`): Diagnosis and fix for two systemd services fighting with `--replace`, causing infinite restart loop.
- [`references/platform-rate-limit-restart-loop.md`](references/platform-rate-limit-restart-loop.md): Platform adapter rate limiting triggers gateway exit → systemd restart loop. Full diagnostic command chain and fix protocol.
- [`references/v0.16-platform-auto-discovery.md`](references/v0.16-platform-auto-discovery.md): **v0.16 critical**: Hermes auto-discovers messaging platforms from credential directories + .env, NOT just config.yaml. Three-layer fix required. (2026-06-08 微光微信重启循环)
- `references/gateway-fallback-v0.10.0.md`: Definitive explanation of v0.10.0's single-entry fallback behavior, log evidence, and fix.
- `scripts/validate-config-yaml.sh`: Idempotent YAML linter for v0.10.0 config.yaml syntax, `default_provider` placement, and unknown field detection.
- `references/v0.10.0-provider-fallback-bug.md`: (Legacy) Root cause, logs, and fix for v0.10.0's silent fallback failure.
- `scripts/verify-gateway-health.sh`: One-liner to check port + PID + log freshness.
## 🛠️ How to Use

Just say: `diagnose hermes gateway` or `fix hermes gateway`. This skill will auto-load and execute the full protocol.

> ✨ Pro tip: After repair, save the working config as a template: `hermes config show > ~/.hermes/templates/gateway-working-config.yaml`.