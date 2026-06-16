# Claude Code 配置排查三步法

> 基于 2026-06-12 腾讯云开发服务器部署实战教训。核心原则：**先看 settings.json，别从 .bashrc 猜；照搬运行中的配置，别加多余项。**

## 配置优先级（从高到低）

```
settings.local.json  >  settings.json  >  .bashrc 环境变量
```

## 三步排查法

### Step 1：确认 settings.json 实际内容

```bash
python3 -c "
import json
d = json.load(open('/home/frankietang/.claude/settings.json'))
e = d.get('env', {})
print('模型:', e.get('ANTHROPIC_MODEL', '缺失'))
print('Token长度:', len(e.get('ANTHROPIC_AUTH_TOKEN', '')))
print('Token前8:', e.get('ANTHROPIC_AUTH_TOKEN', '')[:8])
"
```

**教训**：`cat > file << 'EOF'` 写入后必须用 Python 读回确认，不能假设写入成功。

### Step 2：排查环境变量冲突

```bash
grep -n 'ANTHROPIC\|CLAUDE_CODE' ~/.bashrc
```

有遗留出口就清掉：
```bash
sed -i '/^export ANTHROPIC\|^export CLAUDE_CODE/d' ~/.bashrc
```

### Step 3：检查 settings.local.json 覆盖

```bash
cat ~/.claude/settings.local.json 2>/dev/null
```

常见陷阱：`local.json` 里 `permissions.allow` 含有 `WebSearch` 会重新激活内置搜索，覆盖 `settings.json` 的 `disableBuiltinTools`。

---

## 配置铁律

1. **搬运行中配置 = 从 settings.json 搬，不从 .bashrc 搬** — .bashrc 可能只有部分环境变量
2. **模型名从运行实例确认** — 不同 MiniMax endpoint 要求的模型名不同（`MiniMax-M3` vs `claude-sonnet-4-7-20250514`）
3. **不加多余配置** — 只搬运行中实例确实有的环境变量，不加官方文档的"推荐配置"
4. **API 直连先于 CC 测试** — `curl` 验证 API 通不通，排除 key 问题：

```bash
curl -s https://api.minimaxi.com/anthropic/v1/messages \
  -H "x-api-key: sk-cp-xxx" \
  -H "anthropic-version: 2023-06-01" \
  -H "content-type: application/json" \
  -d '{"model":"MiniMax-M3","max_tokens":10,"messages":[{"role":"user","content":"hi"}]}'
```

## `.bashrc` 重复污染陷阱（2026-06-12 实战）

**症状**：CC 反复报 402 `insufficient balance`，但 curl 直连 API 通。排查发现 `.bashrc` 中 5 条 `ANTHROPIC_AUTH_TOKEN` 同时存在，旧 key 覆盖了 `settings.json` 的新 key。

**根因**：每次调试时 `cat >> ~/.bashrc` 追加环境变量，从不清理旧条目。CC 启动时环境变量优先级覆盖 `settings.json`。

**清查一步法**：
```bash
grep -n 'ANTHROPIC\|CLAUDE_CODE' ~/.bashrc
# 如果多于 4 行 → 已污染
sed -i '/^export ANTHROPIC\|^export CLAUDE_CODE/d' ~/.bashrc
source ~/.bashrc
grep -c ANTHROPIC ~/.bashrc  # 期望 0
```

**防复发**：CC 配置全放 `settings.json`，`.bashrc` 不留任何 ANTHROPIC/CLAUDE_CODE 环境变量。

## 反模式

- ❌ 改了 .bashrc 不清理旧条目 → 5 条 ANTHROPIC_AUTH_TOKEN 同时存在，第一条覆盖后面的
- ❌ `source ~/.bashrc` 后不检查 → 旧条目回流，新配置再次被覆盖
- ❌ 改了 settings.json 不读回确认 → 以为写进去了，实际还是旧的
- ❌ 照搬官方文档加 `ANTHROPIC_DEFAULT_OPUS_MODEL`、`API_TIMEOUT_MS` 等运行实例没有的变量
- ❌ token plan 报 402 就猜"余额不足" → 实际是 key 混淆
