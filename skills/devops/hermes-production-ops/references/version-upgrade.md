# Hermes Remote Version Upgrade — Full Reference

## When to Use
- Hermes Agent running on remote server via systemd
- Old version is a static snapshot (no upstream git)
- Multiple profiles/services on same server
- Need to keep old version as rollback

## Key Steps

### 1. Prechecks
- SSH connectivity, GitHub access, service status, disk space

### 2. Download tarball
```bash
DOWNLOAD_URL=$(curl -s https://api.github.com/repos/NousResearch/hermes-agent/releases/tags/v2026.4.30 | python3 -c "import sys,json; d=json.load(sys.stdin); print(d['tarball_url'])")
curl -sL --retry 3 --retry-delay 5 -o /tmp/hermes-v2026.4.30.tar.gz "$DOWNLOAD_URL"
gzip -t /tmp/hermes-v2026.4.30.tar.gz
```

Use ghproxy or cnb.cool if GitHub direct times out.

### 3. Extract + Configure
```bash
# Extract to new dir
tar -xzf /tmp/hermes-v2026.4.30.tar.gz -C /home/agentuser/.hermes/
mv /home/agentuser/.hermes/NousResearch-hermes-agent-* /home/agentuser/.hermes/hermes-agent-v2026.4.30

# Reuse config
cp /home/agentuser/.hermes/hermes-agent/config.yaml /home/agentuser/.hermes/hermes-agent-v2026.4.30/
cp /home/agentuser/.hermes/hermes-agent/.env /home/agentuser/.hermes/hermes-agent-v2026.4.30/
cp -r /home/agentuser/.hermes/hermes-agent/skills /home/agentuser/.hermes/hermes-agent-v2026.4.30/

# Build venv + install deps
cd /home/agentuser/.hermes/hermes-agent-v2026.4.30
python3 -m venv venv
source venv/bin/activate
pip install -i https://pypi.tuna.tsinghua.edu.cn/simple -e .
pip install -i https://pypi.tuna.tsinghua.edu.cn/simple lark-oapi
```

### 4. Update systemd
For each service file, change:
- `WorkingDirectory` -> new directory path
- `ExecStart` -> new venv python path
Keep `EnvironmentFile` and `--profile` params unchanged.

### 5. Restart and verify
```bash
systemctl daemon-reload
systemctl restart hermes-nanxing.service
systemctl is-active hermes-nanxing.service
# Check feishu connection in logs
journalctl -u hermes-nanxing.service --no-pager -n 30 | grep "connected to wss"
```

### 6. Post-upgrade cleanup
- Fix symlink: `ln -sf /new/venv/bin/hermes /home/agentuser/.local/bin/hermes`
- Old monitoring scripts may need updates (v0.12 uses `hermes doctor` not `hermes --health`)

## Known Risks
| Risk | Mitigation |
|------|-----------|
| lark-oapi missing | Manual pip install |
| GitHub download timeout | Use ghproxy/cnb.cool mirror |
| websockets downgrade | lark-oapi requires websockets<14 |
| Old scripts incompatible | Update process name patterns |

## Rollback
Restore service file from `.bak-YYYYMMDD`, daemon-reload, restart. Old directory untouched.
