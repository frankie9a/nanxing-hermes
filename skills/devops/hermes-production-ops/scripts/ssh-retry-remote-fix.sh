#!/bin/bash
# ssh-retry-remote-fix.sh
# 安全地向 SSH 不稳定的远程服务器（如微光新加坡）传输并执行修复脚本。
# 避免 heredoc 引起的 bash 解析问题，采用 scp + ssh 分离模式。
#
# 用法：
#   ./ssh-retry-remote-fix.sh root@101.32.247.135 /tmp/fix_script.py
#
# 要求：修复脚本必须先在本地写好（使用单引号 heredoc）。

set -euo pipefail

HOST="${1:-root@101.32.247.135}"
SCRIPT_LOCAL="${2:-/tmp/fix_remote.py}"
SCRIPT_REMOTE="/tmp/fix_remote_$(date +%s).py"
MAX_RETRIES="${3:-60}"
DELAY="${4:-15}"

# 检查本地脚本存在
if [ ! -f "$SCRIPT_LOCAL" ]; then
    echo "ERROR: Local script not found: $SCRIPT_LOCAL"
    exit 1
fi

# 检查脚本是否被破坏（巨大文件很可能是 heredoc 导致的残留）
SIZE=$(stat -c%s "$SCRIPT_LOCAL" 2>/dev/null || stat -f%z "$SCRIPT_LOCAL")
if [ "$SIZE" -gt 1048576 ]; then
    echo "WARNING: Script size ${SIZE} bytes (>1MB). Possible corruption from bash heredoc interpolation."
    echo "If this was generated via heredoc, regenerate with: cat > file << 'EOF' (single quotes!)"
    exit 1
fi

echo "Script: $SCRIPT_LOCAL (${SIZE} bytes)"
echo "Target: $HOST"
echo "Max retries: $MAX_RETRIES, delay: ${DELAY}s"
echo ""

for i in $(seq 1 "$MAX_RETRIES"); do
    echo "[$i/$MAX_RETRIES] Trying SSH to $HOST..."
    
    if ssh -o ConnectTimeout=10 -o StrictHostKeyChecking=no "$HOST" "echo 'CONNECTED'" 2>/dev/null | grep -q "CONNECTED"; then
        echo "SSH connected!"
        
        # 1. 上传脚本
        echo "Uploading script..."
        scp -o ConnectTimeout=10 "$SCRIPT_LOCAL" "$HOST:$SCRIPT_REMOTE"
        
        # 2. 执行
        echo "Running script..."
        ssh -o ConnectTimeout=10 "$HOST" "python3 $SCRIPT_REMOTE"
        
        # 3. 清理
        ssh -o ConnectTimeout=10 "$HOST" "rm -f $SCRIPT_REMOTE"
        
        echo "=== REMOTE FIX COMPLETE ==="
        exit 0
    fi
    
    sleep "$DELAY"
done

echo "FAILED: Could not connect to $HOST after $MAX_RETRIES retries ($(($MAX_RETRIES * DELAY / 60)) minutes)"
exit 1
