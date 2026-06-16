# DeepSeek + Codex CLI 验证记录（2026-05-29）

## 背景

验证 Codex CLI v0.130.0 接入 DeepSeek 模型的所有可能路线。

## 验证矩阵

| 路线 | Responses API | Codex CLI 可用 | 阻塞原因 |
|------|--------------|----------------|----------|
| **DeepSeek 官方** | ❌ 404 | ❌ | 无 `/v1/responses` 端点 |
| **ofox.ai → DeepSeek** | ❌ 503 | ❌ | ofox 对 deepseek 模型不支持 responses |
| **火山引擎 → DeepSeek + 过滤代理** | ✅ 200 | ✅ | **需本地代理过滤 `external_web_access`** |
| **ofox.ai → OpenAI GPT** | ✅ 200 | ✅ | **当前最简单可用方案** |

## DeepSeek 官方 API 验证

```bash
# /v1/models ✅ 200
curl -s https://api.deepseek.com/v1/models -H "Authorization: Bearer $DEEPSEEK_API_KEY"
# 返回：deepseek-v4-flash, deepseek-v4-pro

# /v1/chat/completions ✅ 200
curl -s -X POST https://api.deepseek.com/v1/chat/completions \
  -H "Authorization: Bearer $DEEPSEEK_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-v4-flash","messages":[{"role":"user","content":"hi"}]}'
# 返回：正常，带 reasoning_content

# /v1/responses ❌ 404
curl -s -X POST https://api.deepseek.com/v1/responses \
  -H "Authorization: Bearer $DEEPSEEK_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-v4-flash","input":"hi","max_output_tokens":20}'
# 返回：HTTP 404
```

**结论**：DeepSeek 官方不支持 Responses API，Codex CLI v0.130+ 无法直连。

## ofox.ai 中转 DeepSeek 验证

```bash
# ofox → openai/gpt-5.4-mini /responses ✅ 200
curl -s -X POST https://api.ofox.io/v1/responses \
  -H "Authorization: Bearer $OFOXAI_KEY" \
  -d '{"model":"openai/gpt-5.4-mini","input":"hi"}'

# ofox → deepseek/deepseek-v4-flash /responses ❌ 503
curl -s -X POST https://api.ofox.io/v1/responses \
  -H "Authorization: Bearer $OFOXAI_KEY" \
  -d '{"model":"deepseek/deepseek-v4-flash","input":"hi"}'
# 返回：{"error":{"message":"No providers support endpoint 'responses'"}}
```

**结论**：ofox.ai 对 OpenAI 模型支持 Responses API，但对 DeepSeek 模型不支持。

## 火山引擎 DeepSeek 验证

详见 `references/volcano-deepseek-codex-20260529.md`。

## 配置切换方案

已部署 `profiles/` 目录管理多套配置：

```
~/.codex/profiles/
├── ofoxai-gpt.toml          ✅ 可用（当前主用）
├── ofoxai-deepseek.toml     ❌ 不可用
├── deepseek-direct.toml     ❌ 不可用
├── volc-deepseek-flash.toml ✅ 可用（需代理）
└── volc-deepseek-pro.toml   ✅ 可用（需代理）
```

### 切换脚本

```bash
# ~/.codex/switch-profile.sh
source ~/.codex/switch-profile.sh ofoxai-gpt        # GPT-5.4-mini
source ~/.codex/switch-profile.sh volc-deepseek-flash # DeepSeek V4 Flash
```

## 最终结论

截至 2026-05-29：
- **Codex CLI + DeepSeek 官方**：❌ 不可行（无 Responses API）
- **Codex CLI + ofox.ai → DeepSeek**：❌ 不可行（ofox 不支持）
- **Codex CLI + 火山引擎 → DeepSeek + 过滤代理**：✅ **可行**
- **Codex CLI + ofox.ai → GPT**：✅ **最简单可用方案**
