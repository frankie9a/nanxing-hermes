#!/bin/bash
# verify-glm5-endpoint.sh — One-shot GLM-5 health check via curl
# Usage: ./verify-glm5-endpoint.sh

set -euo pipefail

GLM_KEY="${GLM_API_KEY:-$(grep -oP 'GLM_API_KEY=\K.*' ~/.hermes/.env 2>/dev/null | head -1)}"
if [[ -z "$GLM_KEY" ]]; then
  echo "❌ ERROR: GLM_API_KEY not found in ~/.hermes/.env or env" >&2
  exit 1
fi

response=$(curl -s -X POST "https://open.bigmodel.cn/api/paas/v4/chat/completions" \
  -H "Authorization: Bearer $GLM_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"glm-5","messages":[{"role":"user","content":"ping"}],"stream":false}' 2>/dev/null)

if [[ -z "$response" ]]; then
  echo "❌ ERROR: Empty response from GLM-5 API" >&2
  exit 1
elif jq -e '.choices[0].message.content' <<< "$response" >/dev/null 2>&1; then
  content=$(jq -r '.choices[0].message.content' <<< "$response")
  if [[ "$content" == *"ping"* ]] || [[ "$content" == *"PING"* ]]; then
    echo "✅ GLM-5 OK: responds with '$content'"
  else
    echo "⚠️  GLM-5 OK but unexpected response: '$content'"
  fi
else
  error_msg=$(jq -r '.error.message // .message // "unknown error"' <<< "$response")
  echo "❌ GLM-5 ERROR: $error_msg" >&2
  exit 1
fi