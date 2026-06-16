# Hermes Multi-Version Coexistence Audit

## When to Use
- `hermes --version` output disagrees with observed gateway behavior
- Server has multiple `hermes-agent-v*` directories under `~/.hermes/`
- User reports "another server is on v0.14 but this one says v0.10"
- systemd service runs one version while CLI entrypoint resolves to another

## Root Cause Pattern
Hermes upgrades often leave old source directories and symlinks intact. The gateway systemd unit may point to a new pip-installed venv (`hermes-agent-v0.14.0/venv/`), while the user's shell `PATH` still resolves `hermes` through an old symlink (`~/.local/bin/hermes -> hermes-agent/venv/bin/hermes`). Result: the interactive CLI and the persistent gateway are different codebases with different feature sets.

## Full Audit Chain

Run every step -- skipping any step risks a false conclusion.

### 1. CLI entrypoint
```bash
which hermes
ls -la $(which hermes)
```
Check whether it is a symlink, and where it points. Note the target directory version string.

### 2. CLI-reported version
```bash
hermes --version
```
This is the version of the binary resolved by the shell. It may NOT be the version running the gateway.

### 3. All directories on disk
```bash
ls -la ~/.hermes/ | grep hermes-agent
```
Look for:
- `hermes-agent` (raw source checkout, often v0.10.0 or whatever was first cloned)
- `hermes-agent-v0.12.0`, `hermes-agent-v0.14.0` (versioned directories)
- Symlinks like `hermes-agent-v2026.4.30 -> hermes-agent`

### 4. systemd service files
```bash
systemctl list-unit-files | grep hermes
ls -la /etc/systemd/system/ | grep hermes
```
Service names may be `hermes.service`, `hermes-nanxing.service`, `hermes-wg2.service`, etc. Never assume the default name.

### 5. Active service -> runtime binary
```bash
systemctl cat <service-name>
ps aux | grep hermes | grep -v grep
```
Cross-reference the `ExecStart` path in the unit file with the actual running process command line. Confirm the Python interpreter and module path.

### 6. Runtime binary version
```bash
<ExecStart-path> --version
# e.g.
~/.hermes/hermes-agent-v0.14.0/venv/bin/python -m hermes_cli.main --version
```

### 7. pip-installed metadata (when installed via pip/venv)
```bash
cat ~/.hermes/hermes-agent-v0.14.0/venv/lib/python*/site-packages/hermes_agent-*.dist-info/METADATA | grep Version
```

### 8. Source checkout metadata (when installed from git)
```bash
cat ~/.hermes/hermes-agent/pyproject.toml | grep version
cat ~/.hermes/hermes-agent/RELEASE_v*.md | head -1
```

## Decision Matrix

| CLI version | Gateway version | Action |
|-------------|----------------|--------|
| Same | Same | No drift. Proceed with normal ops. |
| Old (e.g. v0.10) | New (e.g. v0.14) | **Drift detected.** Update CLI symlink to match gateway. Verify `hermes` subcommands behave correctly. Schedule old-dir cleanup with 24h observation window. |
| New | Old | Rare. Usually means systemd unit was not updated after upgrade. Edit unit file `ExecStart` and reload. |
| Multiple old dirs exist, none active | -- | Safe to archive/delete old directories after confirming no other service references them (`grep -r /old/path /etc/systemd/`) and no process holds files open (`lsof +D`). |

## Fix: Unify CLI to Match Gateway

Assuming gateway is the canonical runtime (v0.14.0) and CLI symlink is stale (v0.10.0):

```bash
# 1. Update symlink
ln -sf ~/.hermes/hermes-agent-v0.14.0/venv/bin/hermes ~/.local/bin/hermes

# 2. Verify version
hermes --version
# Should now match gateway version

# 3. Smoke-test critical subcommands
hermes config show | head -5
hermes tools list | head -5
hermes --help | head -5
```

## Safe Cleanup of Old Directories

**Never delete immediately.** Follow this sequence:

1. **Audit** -- run the full audit chain above to confirm the active directory.
2. **Reference check** -- `grep -r "old-dir-path" /etc/systemd/system/` to confirm no unit references it.
3. **Process check** -- `lsof +D old-dir-path` to confirm no open file handles.
4. **Backup** -- for raw source checkouts (`hermes-agent` without version suffix), backup `skills/` and `pyproject.toml`.
5. **Schedule** -- use `cronjob` with a 24h delay rather than immediate deletion, so any missed dependency surfaces during the observation window.

### Cronjob Pattern
```bash
# Schedule cleanup 24 hours after unification
cronjob create --name "Hermes old-dir cleanup" \
  --schedule "24h" \
  --script "safe-cleanup-old-hermes.sh" \
  --no-agent \
  --deliver origin
```
The script should perform triple safety checks (gateway version, CLI symlink, no process holds) and abort with a loud report if any check fails.

See `scripts/safe-cleanup-old-hermes.sh` for a reusable implementation.

## Pitfalls
- `hermes --version` alone is insufficient -- it only tells you the CLI entrypoint version, not the gateway version.
- `systemctl status hermes` may fail with "unit not found" if the service uses a custom name like `hermes-nanxing.service`.
- Deleting an old directory before checking systemd unit files can leave a broken service if another profile still references it.
- v0.13+ introduces `TimeoutStopSec=120` and `drain_timeout=60s`. If upgrading from v0.10/v0.12, the systemd unit file must be rewritten -- do not reuse old unit files verbatim.
- `~/.hermes/scripts/` may be owned by `root` from previous manual operations; `chown` to `agentuser` before writing new scripts.

## Session Anchor
- **Nanxing server** (2026-05-26): Three directories coexisted: `hermes-agent`(v0.10.0), `hermes-agent-v0.12.0`, `hermes-agent-v0.14.0`. `~/.local/bin/hermes` symlink pointed to v0.10.0, while `hermes-nanxing.service` `ExecStart` pointed to v0.14.0 venv. Gateway was actually running v0.14.0; CLI entrypoint still reported v0.10.0.
- **Weiguang server** (2026-05-26): v0.14.0, pip-installed under `/root/hermes_env/`. systemd `hermes.service` not found (previously failed), currently running manually.
