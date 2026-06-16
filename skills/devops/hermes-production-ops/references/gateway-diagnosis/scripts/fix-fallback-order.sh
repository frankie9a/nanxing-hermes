#!/bin/bash
# fix-fallback-order.sh — safely reorder fallback_providers in config.yaml
# Usage: ./fix-fallback-order.sh <target-provider> [config-path]
# Example: ./fix-fallback-order.sh deepseek-chat ~/.hermes/config.yaml

set -e

target_provider="${1:-deepseek-chat}"
config_path="${2:-$HOME/.hermes/config.yaml}"

if [[ ! -f "$config_path" ]]; then
  echo "ERROR: config file not found: $config_path" >&2
  exit 1
fi

# Extract current fallback list (lines after 'fallback_providers:' until blank line or EOF)
start_line=$(grep -n '^fallback_providers:' "$config_path" | cut -d: -f1 | head -1)
if [[ -z "$start_line" ]]; then
  echo "ERROR: 'fallback_providers:' not found in $config_path" >&2
  exit 1
fi

end_line=$(awk -v start="$start_line" 'NR > start && /^\s*$/ {print NR-1; exit} END {if(NR==start) print NR}' "$config_path")
if [[ -z "$end_line" ]] || [[ "$end_line" == "0" ]]; then
  end_line=$(wc -l < "$config_path")
fi

# Extract lines 1 to start_line-1
head -n $((start_line-1)) "$config_path" > /tmp/newcfg

# Write fallback_providers header
echo "fallback_providers:" >> /tmp/newcfg

# Write target provider first
echo "  - $target_provider" >> /tmp/newcfg

# Write all other providers (excluding target) in original order
sed -n "${start_line},${end_line}p" "$config_path" | \
  grep -v "^- $target_provider$" | \
  sed 's/^  //; s/^ *//' | \
  grep -v '^$' | \
  sed 's/^/- /' | \
  sed 's/^/- /' | \
  sed 's/^  //' >> /tmp/newcfg

# Append rest of file
sed -n "$((end_line+1)),\$p" "$config_path" >> /tmp/newcfg

# Replace config
mv /tmp/newcfg "$config_path"
echo "✅ fallback_providers reordered. '$target_provider' is now first."
