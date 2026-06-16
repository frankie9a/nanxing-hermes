# volc_proxy.py 已知缺陷

> 文件：`~/.codex/volc_proxy.py`  
> 用途：Codex CLI ↔ 火山引擎 DeepSeek 过滤代理  
> 最后审计：2026-06-01

---

## Bug #1：status 补丁演进 — 两轮修复 ✅ 终版已应用 (2026-06-01)

### Round 1（2026-05-30）：条件补丁

**现象**：无条件补 status 导致简单请求 400 `Mismatch type []*responses.ContentItem`。

**Round 1 修复**：只在前序对话存在时补：
```python
if 'previous_response_id' in data and isinstance(data.get('input'), list):
```

### Round 2（2026-06-01 晚）：条件补丁再次失效

**现象**：新会话（无 `previous_response_id`）也 400 `MissingParameter: input.status`。

**debug 证据**：`prev_resp=False` 但火山引擎仍要求 status。

**根因**：火山引擎 `/v3/responses` 升级了，对所有 list input 都要求 status，不限于续接场景。

**终版修复**（移除 `previous_response_id` 条件）：
```python
if isinstance(data.get('input'), list):
    patched = 0
    for item in data['input']:
        if isinstance(item, dict) and 'status' not in item:
            item['status'] = 'completed'
            patched += 1
```

**教训**：火山引擎 `/v3/responses` API 行为不稳定，status 规则在 36h 内变了两次。代理无条件补 status 是最安全的默认策略。

---

## Bug #2：external_web_access 过滤不彻底（中等）

**位置**：第 33-45 行

代理过滤了 tools 数组中外层 `type == 'external_web_access'` 的工具定义和工具对象内嵌的 `external_web_access` 字段。但 Codex CLI 0.135.0 启用了 `network_access = "enabled"` 后，可能在更深的嵌套层级（如 `client_metadata` 或其他工具元数据）也携带该字段。

**现象**（历史）：
```
InvalidParameter: json: unknown field "external_web_access"
```

**当前状态**：`client_metadata` 整体删除（第 48 行），大部分场景已覆盖。但 Codex CLI 版本更新可能引入新位置。

---

## Bug #3：单点故障 ✅ 已修复 (2026-06-01)

代理原是手动 `bash -lic` 启动的裸进程，崩溃后 Codex 链路中断，无自动重启。

**修复**：升级为 systemd user service（`~/.config/systemd/user/volc-proxy.service`）：
- `Restart=always` + `RestartSec=3` — 崩溃自动重启
- `WantedBy=default.target` — 开机自启
- 日志输出到 journald（干净）

服务文件见 `templates/volc-proxy.service`。

## 健壮性升级（2026-06-01）

除 systemd 化外，代理脚本本身也做了三项改进：

1. **多线程支持**：`ThreadingMixIn` 替代默认单线程，避免高峰期请求排队
2. **Debug 日志可控**：`VOLC_PROXY_DEBUG` 环境变量控制详细日志，默认关闭。旧版每请求写 10KB+ debug 数据到 `/tmp/volc_debug.log`，一天可达 180MB
3. **环境变量驱动配置**：`VOLC_PROXY_PORT` 可自定义端口

升级前旧日志清理：
```bash
rm -f /tmp/volc_debug.log ~/.codex/volc_proxy_new.log
```

---

## 历史错误日志参考

```
[proxy] HTTP 400: external_web_access  ← Bug #2
[proxy] HTTP 400: Mismatch type []*responses.ContentItem  ← Bug #1
[proxy] HTTP 401: AuthenticationError  ← ARK_API_KEY 未传递（代理转发 auth header）
[proxy] HTTP 404: gpt-5.4  ← 火山引擎无此模型，非 bug
```
