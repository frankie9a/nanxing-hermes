# Claude Code 模型切换与故障转移（来自 cc-worker）

当 weelinking/中转站 Claude 频道不可靠时（实测 ~85.71% 可用性），需要多 Provider 故障转移。

## 预提交 Provider 健康检查

```bash
# 1. 测试 API 连通性
STATUS=$(curl -s --max-time 15 -X POST "https://api.weelinking.com/v1/chat/completions" \
  -H "Authorization: Bearer $TOKEN" \
  -d '{"model":"claude-haiku-4-5-20251001","max_tokens":10,"messages":[{"role":"user","content":"ok"}]}' \
  | python3 -c "import sys,json; d=json.load(sys.stdin); print('OK' if 'choices' in d else 'FAIL')")

# 2. 如果 FAIL，切换 settings.json
if [ "$STATUS" != "OK" ]; then
  cp /root/.claude/settings.json.dsv4 /root/.claude/settings.json
fi
```

## 备份 Config 方案

准备多份 settings.json 变体：
- `settings.json.haiku.bak` — Claude Haiku via weelinking
- `settings.json.dsv4` — DeepSeek V4-Flash via weelinking
- `settings.json.openrouter` — OpenRouter backup

## 关键原则

CC Worker 在每次任务时重新读取 settings.json，切换无需重启 daemon。
新任务使用新配置，运行中的任务不受影响。
