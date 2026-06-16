#!/bin/bash
# download-optional-skill.sh — 网络不稳定时下载单个 optional skill
# Usage: ./download-optional-skill.sh <category/skill-name>
# Example: ./download-optional-skill.sh finance/pptx-author

set -euo pipefail

SKILL_PATH="${1:-}"
if [ -z "$SKILL_PATH" ]; then
    echo "Usage: $0 <category/skill-name>"
    echo "Example: $0 finance/pptx-author"
    exit 1
fi

HERMES_HOME="${HERMES_HOME:-$HOME/.hermes}"
OPTIONAL_DIR="${HERMES_OPTIONAL_SKILLS:-$HERMES_HOME/optional-skills}"
RAW_URL="https://raw.githubusercontent.com/NousResearch/hermes-agent/main/optional-skills/$SKILL_PATH/SKILL.md"

mkdir -p "$OPTIONAL_DIR/$SKILL_PATH"
echo "Downloading: $SKILL_PATH"
if curl -sL "$RAW_URL" -o "$OPTIONAL_DIR/$SKILL_PATH/SKILL.md"; then
    echo "✓ Saved to: $OPTIONAL_DIR/$SKILL_PATH/SKILL.md"
    echo ""
    echo "Next steps:"
    echo "  export HERMES_OPTIONAL_SKILLS=$OPTIONAL_DIR"
    echo "  hermes skills install official/$SKILL_PATH --yes"
else
    echo "✗ Download failed. Checking if skill exists..."
    curl -s "https://api.github.com/repos/NousResearch/hermes-agent/contents/optional-skills/$(dirname $SKILL_PATH)" | grep '"name"' | head -10
    exit 1
fi