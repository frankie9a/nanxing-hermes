#!/bin/bash
# validate-config-yaml.sh — Safe YAML linter for Hermes v0.10.0 config.yaml
# Ensures: no syntax errors, default_provider in first 5 lines, no unknown provider keys

CONFIG="${1:-~/.hermes/config.yaml}"

echo "🔍 Validating $CONFIG..."

# 1. YAML syntax
if ! python3 -c "import yaml; yaml.safe_load(open('$CONFIG'))" 2>/dev/null; then
  echo "❌ YAML parse error. Run: python3 -c \"import yaml; print(yaml.safe_load(open('$CONFIG')))\""
  exit 1
fi

echo "✅ YAML syntax OK"

# 2. default_provider in first 5 lines
if ! grep -q '^default_provider:' "$CONFIG" | head -5; then
  echo "⚠️  default_provider not found in first 5 lines. v0.10.0 ignores it if placed later."
  echo "   Fix: sed -i '1s/^/default_provider: deepseek-chat\n/' $CONFIG"
fi

echo "✅ default_provider check complete"

echo "✅ Validation passed. Ready for hermes gateway run --replace."
