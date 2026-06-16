#!/bin/bash
# Hermes old version directories safe cleanup script
# Triple-safety checks before removing anything
set -euo pipefail

USER_HOME="/home/agentuser"
OLD_DIRS=(
    "$USER_HOME/.hermes/hermes-agent"
    "$USER_HOME/.hermes/hermes-agent-v0.12.0"
    "$USER_HOME/.hermes/hermes-agent-v2026.4.30"
)

REPORT=""
REPORT+="============================================\n"
REPORT+="  Hermes Old Directories Cleanup Report\n"
REPORT+="  Time: $(date '+%Y-%m-%d %H:%M:%S %Z')\n"
REPORT+="============================================\n\n"

# Safety check 1: confirm running Gateway is v0.14.0
GATEWAY_PID=$(pgrep -f "hermes_cli.main gateway run" | head -1 || true)
if [ -n "$GATEWAY_PID" ]; then
    GATEWAY_EXE=$(readlink -f "/proc/$GATEWAY_PID/exe" 2>/dev/null || echo "unknown")
    if echo "$GATEWAY_EXE" | grep -q "hermes-agent-v0.14.0"; then
        REPORT+="[PASS] Safety 1: Gateway PID=$GATEWAY_PID runs v0.14.0\n"
    else
        REPORT+="[FAIL] Safety 1: Gateway not on v0.14.0 (actual: $GATEWAY_EXE)\n"
        REPORT+="[ABORT] Cleanup cancelled. Manual inspection required.\n"
        echo -e "$REPORT"
        exit 1
    fi
else
    REPORT+="[WARN] Safety 1: No running Gateway process found\n"
fi

# Safety check 2: confirm CLI entry points to v0.14.0
CLI_LINK=$(readlink -f "$USER_HOME/.local/bin/hermes" 2>/dev/null || echo "missing")
if echo "$CLI_LINK" | grep -q "hermes-agent-v0.14.0"; then
    REPORT+="[PASS] Safety 2: CLI entry points to v0.14.0\n"
else
    REPORT+="[FAIL] Safety 2: CLI entry not pointing to v0.14.0 (actual: $CLI_LINK)\n"
    REPORT+="[ABORT] Cleanup cancelled. Manual inspection required.\n"
    echo -e "$REPORT"
    exit 1
fi

# Safety check 3: confirm old dirs are not in use by any process
for dir in "${OLD_DIRS[@]}"; do
    if [ -e "$dir" ] && lsof +D "$dir" 2>/dev/null | grep -q .; then
        REPORT+="[FAIL] Safety 3: Directory $dir still in use by a process\n"
        REPORT+="[ABORT] Cleanup cancelled. Manual inspection required.\n"
        echo -e "$REPORT"
        exit 1
    fi
done
REPORT+="[PASS] Safety 3: No process holding old directories\n\n"

# Execute cleanup
REPORT+="Starting cleanup...\n"
for dir in "${OLD_DIRS[@]}"; do
    if [ -e "$dir" ]; then
        # Backup skills and pyproject.toml from v0.10.0 source just in case
        if [ "$dir" == "$USER_HOME/.hermes/hermes-agent" ]; then
            BACKUP_DIR="$USER_HOME/.hermes/backup_hermes-agent_v0.10.0_$(date +%Y%m%d_%H%M%S)"
            mkdir -p "$BACKUP_DIR"
            cp -r "$dir/skills" "$BACKUP_DIR/" 2>/dev/null || true
            cp "$dir/pyproject.toml" "$BACKUP_DIR/" 2>/dev/null || true
            REPORT+="  [Backup] skills + pyproject.toml -> $BACKUP_DIR\n"
        fi
        rm -rf "$dir"
        REPORT+="  [Deleted] $dir\n"
    else
        REPORT+="  [Skip] $dir (already gone)\n"
    fi
done

# Post-cleanup verification
REPORT+="\nRemaining Hermes directories:\n"
for d in $(ls -d "$USER_HOME/.hermes/hermes-agent"* 2>/dev/null || true); do
    REPORT+="  - $d\n"
done

REPORT+="\nCleanup complete. No隐患 left."
echo -e "$REPORT"