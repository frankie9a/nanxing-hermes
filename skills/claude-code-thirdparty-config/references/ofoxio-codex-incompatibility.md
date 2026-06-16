# ofox.io + Codex CLI 兼容性分析

> 验证时间：2026-06-01  
> Codex CLI 版本：0.135.0

## 结论：不可直连

**ofox.io 只支持 `/v1/chat/completions`，Codex CLI 强制走 `/v1/responses`。两者不兼容。**

## 实测

```bash
# ofox.io /v1/responses → 404（所有模型）
$ curl -X POST "https://api.ofox.io/v1/responses" \
  -H "Authorization: Bearer $KEY" \
  -d '{"model":"openai/gpt-5.4-mini","input":[{"role":"user","content":"hi"}]}'
{"error":{"code":null,"message":"resource not found (404)"}}

# ofox.io /v1/chat/completions → 正常
$ curl -X POST "https://api.ofox.io/v1/chat/completions" \
  -H "Authorization: Bearer $KEY" \
  -d '{"model":"deepseek/deepseek-v4-pro","messages":[{"role":"user","content":"hi"}]}'
{"choices":[{"message":{"content":"Hi there! 👋"}}]}
```

## 可行方案

要使用 ofox.io，需要编写 **responses → chat 格式转换代理**：

```
Codex CLI → POST /v1/responses → [转换代理] → POST /v1/chat/completions → ofox.io
```

工作量远大于当前 volc_proxy.py 的字段过滤（轻量修改 vs 完整格式转换）。

**建议**：优先修复 volc_proxy.py（火山引擎渠道），ofox.io 仅作远期备用。
