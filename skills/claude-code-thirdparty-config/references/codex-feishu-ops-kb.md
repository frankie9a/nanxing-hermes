# Codex 飞书端运维知识库

> 此文件镜像自南星服务器 `~/.codex/KB-codex-feishu-ops.md`
> 最后更新：2026-05-31

## 一、架构速览

```
飞书客户端
    ↕
cc-connect (v1.3.2, systemd user service)
    ↕
Codex CLI (~/.codex/config.toml)
    ↕
volc_proxy.py (127.0.0.1:8791) ← 仅 volc provider 需要
    ↕
火山引擎 /api/v3/responses (deepseek-v4-pro/flash)
```

或直连：
```
Codex CLI → ofoxai (api.ofox.io/v1, GPT-5.4-mini) ← 不用代理
```

## 二、volc_proxy.py 修复记录

### 修复 #1：MissingParameter input.status（2026-05-31）

**根因**：火山引擎 `/api/v3/responses` 要求所有 input items 带 `status` 字段，原代理只在 `previous_response_id` 存在时补 status。

**修复**：移除 `previous_response_id` 前置条件 → 无条件给所有 list 型 input items 补 `status: 'completed'`。

### 修复 #2：unknown field external_web_access（2026-05-31）

**根因**：Codex CLI 发送的 `web_search` 工具内嵌了 `external_web_access: false` 属性。代理只按 tool type 过滤，未清理工具内嵌字段。

```json
{"type": "web_search", "external_web_access": false}
```

**修复**：遍历 tools 数组，删除每个工具中的 `external_web_access` 内嵌字段。

### 代理当前过滤逻辑汇总

| 步骤 | 处理 | 原因 |
|------|------|------|
| 1 | 移除 `external_web_access`, `web_search_preview`, `namespace` 工具类型 | 火山引擎不支持 |
| 1b | 剥离 `web_search` 上的 `external_web_access` 内嵌字段 | 类型过滤无法捕获 |
| 2 | 删除 `client_metadata` | 火山引擎不认 |
| 3 | 为所有 input items 补 `status: "completed"` | 火山引擎强制要求 |

## 三、DeepSeek ↔ ofoxai 切换

**飞书端 `/model` 命令**：仅限同 provider 内切换模型名，跨 provider 需南星执行脚本。

**南星切换指令**：老唐说"切DeepSeek"或"切GPT"，南星执行：
```bash
~/.codex/switch-provider.sh volc    # → DeepSeek V4 Pro
~/.codex/switch-provider.sh ofoxai  # → GPT-5.4-mini
```

## 四、运维命令速查

```bash
# 服务状态
systemctl --user status cc-connect.service

# 代理状态
ss -tlnp | grep 8791

# 代理重启
kill $(ss -tlnp | grep 8791 | grep -oP 'pid=\K\d+')
python3 ~/.codex/volc_proxy.py >> ~/.codex/volc_proxy.log 2>&1 &

# 查看日志
tail -f ~/.codex/volc_proxy.log
journalctl --user -u cc-connect.service -f
```

## 五、故障排查流程

```
Codex 飞书端报错
    ├─ 1. 查 cc-connect 日志
    ├─ 2. 查代理日志
    │   └─ HTTP 400 + MissingParameter → status 注入
    │   └─ HTTP 400 + unknown field → 查 /tmp/volc_debug.log
    │   └─ ToolNotOpen → 开通火山引擎 web_search
    │   └─ stream disconnected → 检查代理是否运行
    └─ 3. 直接测试 Codex CLI
        cd ~/projects && echo "hi" | codex exec --skip-git-repo-check --
```

## 六、火山引擎已知限制

| 限制 | 说明 |
|------|------|
| `wire_api = "responses"` | 必须用 Responses API |
| `input.status` | 所有 input items 必须有 status 字段 |
| `client_metadata` | 不支持，代理自动删除 |
| `external_web_access` 字段 | 不支持，代理自动清除 |
| `namespace` 工具 | 不支持，代理自动过滤 |
| `web_search` 工具 | 需额外开通 |
| `reasoning_content` | 流式模式有警告（不影响输出） |
| 模型 metadata | 非内置模型需手动 `[models_metadata]` |
