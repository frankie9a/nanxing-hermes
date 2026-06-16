# Codex Sandbox 会话日志诊断

## 背景

cc-connect 桥接 Codex 到飞书时，沙箱策略由 cc-connect 管理（`permission_profile.type = "managed"`），而非 Codex CLI 原生 `config.toml` 的 sandbox 设置。

cc-connect `config.toml` 中设置 `sandbox = "danger-full-access"` 后，实际传给 Codex 的可能仍为 `workspace-write` + `network_access: false`。

## 快速诊断

```bash
# 找到最近会话
SESSION=$(ls -t ~/.codex/sessions/$(date +%Y/%m/%d)/ | head -1)
SESSION_PATH=~/.codex/sessions/$(date +%Y/%m/%d)/$SESSION

# 检查沙箱策略（第一个 turn_context 行）
python3 -c "
import json
with open('$SESSION_PATH') as f:
    for line in f:
        d = json.loads(line)
        if d.get('type') == 'turn_context':
            sp = d['payload'].get('sandbox_policy', {})
            pp = d['payload'].get('permission_profile', {})
            print('=== sandbox_policy ===')
            print(json.dumps(sp, indent=2))
            print('=== permission_profile (file_system) ===')
            fs = pp.get('file_system', {})
            print(json.dumps(fs, indent=2))
            print('=== network ===')
            print('network_access:', sp.get('network_access'))
            print('permission_profile.network:', pp.get('network'))
            break
"
```

## 已知发现（2026-06-02 ofox.io 测试）

| 配置 | cc-connect config | 实际生效 |
|------|------------------|---------|
| sandbox | `danger-full-access` | `workspace-write` |
| network | N/A (danger-full-access 应含网络) | `false` |
| writable_roots | 应全文件系统 | 仅 3 个目录 |

### 影响

1. **Playwright run.js** — 写临时文件到 skill 目录（只读）→ EROFS
2. **curl / 任何网络调用** — 沙箱禁网 → `Could not resolve host`
3. **skill 安装器** — 无法从 GitHub 下载 → DNS 解析失败

### 临时绕过

```bash
# 把 run.js 复制到 /tmp，修改 temp file 路径
cp ~/.codex/skills/playwright-skill/run.js /tmp/run-fixed.js
sed -i 's|path.join(__dirname,|path.join("/tmp",|' /tmp/run-fixed.js
cd ~/.codex/skills/playwright-skill
node /tmp/run-fixed.js /tmp/playwright-test-*.js
```

## 跟 cc-connect 版本的关系

v1.3.2 实测存在此问题。需确认更高版本是否修复。
