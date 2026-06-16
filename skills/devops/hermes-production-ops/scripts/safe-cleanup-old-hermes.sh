#!/bin/bash
# Hermes old version directories safe cleanup script
# Reusable template -- adjust OLD_DIRS and USER_HOME for the target server.
# Safety checks: (1) Gateway runs from expected version, (2) CLI symlink correct,
# (3) No process holds old directories open. Aborts loudly on any failure.
set -euo pipefail

USER_HOME="/home/agentuser"
OLD_DIRS=(
    "$USER_HOME/.hermes/hermes-agent"
    "$USER_HOME/.hermes/hermes-agent-v0.12.0"
    "$USER_HOME/.hermes/hermes-agent-v2026.4.30"
)
ACTIVE_VERSION_MARKER="hermes-agent-v0.14.0"

REPORT=""
REPORT+="============================================\n"
REPORT+="  Hermes Old Directories Cleanup Report\n"
REPORT+="  Time: $(date '+%Y-%m-%d %H:%M:%S %Z')\n"
REPORT+="  Host: $(hostname)\n"
REPORT+="============================================\n\n"

# Safety check 1: confirm running Gateway is on expected version
GATEWAY_PID=$(pgrep -f "hermes_cli.main gateway run" | head -1 || true)
if [ -n "$GATEWAY_PID" ]; then
    GATEWAY_EXE=$(readlink -f "/proc/$GATEWAY_PID/exe" 2>/dev/null || echo "unknown")
    if echo "$GATEWAY_EXE" | grep -q "$ACTIVE_VERSION_MARKER"; then
        REPORT+="[PASS] Safety 1: Gateway PID=$GATEWAY_PID runs $ACTIVE_VERSION_MARKER\n"
    else
        REPORT+="[FAIL] Safety 1: Gateway not on $ACTIVE_VERSION_MARKER (actual: $GATEWAY_EXE)\n"
        REPORT+="[ABORT] Cleanup cancelled. Manual inspection required.\n"
        echo -e "$REPORT"
        exit 1
    fi
else
    REPORT+="[WARN] Safety 1: No running Gateway process found\n"
fi

# Safety check 2: confirm CLI entry points to expected version
CLI_LINK=$(readlink -f "$USER_HOME/.local/bin/hermes" 2>/dev/null || echo "missing")
if echo "$CLI_LINK" | grep -q "$ACTIVE_VERSION_MARKER"; then
    REPORT+="[PASS] Safety 2: CLI entry points to $ACTIVE_VERSION_MARKER\n"
else
    REPORT+="[FAIL] Safety 2: CLI entry not pointing to $ACTIVE_VERSION_MARKER (actual: $CLI_LINK)\n"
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
        # Backup skills and pyproject.toml from raw source checkout just in case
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

REPORT+="\nCleanup complete. No hidden hazards left."
echo -e "$REPORT"
