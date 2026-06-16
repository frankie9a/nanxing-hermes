# cc-connect 运维手册 (2026-06-10)

## 架构

```
老唐 → 飞书 → cc-connect → moon-bridge(:8790) → DeepSeek API
```

**关键认知**：飞书端 Codex 的 AGENTS.md / instructions.md / profiles 在此路径下不会被读取。行为约束必须通过 moon-bridge `system_prompt` 注入。

## 配置位置

- **cc-connect 主配置**: `/home/agentuser/.cc-connect/config.toml`
- **moon-bridge 配置**: `/home/agentuser/.moon-bridge/config.yml`
- **systemd (cc-connect)**: `/home/agentuser/.config/systemd/user/cc-connect.service`
- **systemd (moon-bridge)**: `/home/agentuser/.config/systemd/user/moon-bridge.service`
- **环境变量**: `/home/agentuser/.config/systemd/user/cc-connect.service.d/env.conf`

## 关键配置 (cc-connect config.toml)

```toml
[projects.agent.options]
model = "deepseek-v4-pro"     # ⚠️ 必须与 moon-bridge offers 一致

[projects.platforms.options]
tool_messages = false
thinking_messages = false
progress_style = "compact"
silent = true                 # 2026-06-10 新增：更强制抑制
```

## 关键配置 (moon-bridge config.yml)

```yaml
providers:
  deepseek:
    api_key: "sk-ae22..."       # ⚠️ 不支持 ${VAR}，必须硬编码
    base_url: "https://api.deepseek.com/anthropic"
    offers:
      - model: deepseek-v4-pro
      - model: deepseek-v4-flash
      - model: deepseek-chat

defaults:
  model: "deepseek-v4-pro"
  system_prompt: |
    安全红线 + 飞书端输出规则 + 交付规范
```

## moon-bridge system_prompt（2026-06-10 新增）

API 层注入 system prompt，解决 AGENTS.md 在 cc-connect 路径下不生效的问题。包含：
- 安全红线：禁止读取/输出 API_KEY 文件
- 飞书端规则：禁止 🔧 工具 #N、🧾 Bash、🟢 状态 等格式
- 交付规范：三轮交付、零工具调用确认

## 重启

```bash
systemctl --user restart moon-bridge
systemctl --user restart cc-connect
```

## 验证

```bash
# 端到端验证（curl 模拟实际请求）
curl -s http://127.0.0.1:8790/v1/responses \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-v4-pro","input":"说一个字：好","max_output_tokens":10}' \
  | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('status'))"
# 期望: incomplete（非 401/404/FAIL）
```

## 常见陷阱

1. **moon-bridge `${VAR}` 不展开**：不支持环境变量语法，必须硬编码 key
2. **AGENTS.md 不生效**：飞书路径不读 AGENTS.md，用 system_prompt 替代
3. **API key 泄露**：Codex 可能 cat .env，system_prompt 加安全红线
4. **模型名不一致**：cc-connect model 字段必须与 moon-bridge offers 匹配

## 模型名变更历史

| 日期 | 模型 | 原因 |
|------|------|------|
| 2026-06-06 | `doubao-seed-2-0-lite-260428` | 火山引擎原生模型 |
| 2026-06-08 | `deepseek-chat` | 火山 ARK key 失效，切 DeepSeek 直连 |
| 2026-06-09 | `deepseek-v4-pro` | moon-bridge key 过期修复，统一模型名 |
