# Gateway Process Not Starting — Session Evidence (2026-05-26)

## 🔑 Core Insight

When `hermes gateway` fails to start, *no amount of config.yaml patching fixes it*. The only reliable escape hatch is:

```bash
hermes chat -q 'test' --provider <X>
```

This bypasses all gateway initialization (SQLite, session store, YAML parsing, systemd service bugs) and uses the same provider logic.

## 📜 Observed Failure Patterns

| Pattern | Evidence from This Session |
|---------|----------------------------|
| **Silent exit, no banner** | `hermes gateway run --replace` returned no output; no `┌─────────┐` banner. |
| **`systemctl --user is-active` says `active` but no messages processed** | `systemctl --user is-active hermes-gateway` → `active`, yet `hello` received zero response. |
| **`gateway not reading config.yaml`** | `ps aux | grep hermes` showed no `config.yaml` in command line; `journalctl` and log inspection confirmed no config loading. |
| **`--verbose` shows `✓ feishu connected` but then 401 on qwen-plus** | Proves gateway starts and connects, but loads *only* `qwen-plus` — ignoring `config.yaml` providers. |

## 💬 User Instruction Anchored

> "最基本的，这个gway要启动啊，飞书才能正常。我不是程序员啊。"

This is the north star: when the gateway won't start, the fix must be *atomic*, *executable*, and *require zero configuration literacy.*

## ✅ Verified Working Commands (2026-05-26)

- `hermes chat -q 'test' --provider deepseek-chat --model deepseek-v4-flash --timeout 25` → `"你好！😊"`
- `hermes chat -q 'test' --provider deepseek-pro --model deepseek-v4-pro --timeout 25` → `"微光在线，一切正常。需要我做什么？"`

Both succeeded. Both bypassed all gateway failures.