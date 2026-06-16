#!/bin/bash
# verify-gateway-health.sh — Hermes v0.10.0+ health check
# Usage: ./verify-gateway-health.sh

set -e

echo "🔍 Checking Hermes gateway health..."

echo "1. Version:" && hermes --version 2>/dev/null || echo "❌ hermes not in PATH"

echo "2. Port binding:" && ss -tlnp | grep ':8000' 2>/dev/null || echo "❌ Not listening on :8000"

echo "3. Process:" && ps aux | grep -E '(hermes.*gateway|python.*hermes)' | grep -v grep 2>/dev/null || echo "❌ No gateway process found"

echo "4. Platform config:" && hermes gateway list 2>/dev/null | head -5 || echo "❌ No platforms configured (run 'hermes gateway setup')"

echo "5. Log freshness:" && tail -n 3 /var/log/hermes.log 2>/dev/null | head -1 | grep -q "Starting" && echo "✅ Gateway log shows recent start" || echo "⚠️  No recent 'Starting' log entry"

echo "✅ Health check complete."
