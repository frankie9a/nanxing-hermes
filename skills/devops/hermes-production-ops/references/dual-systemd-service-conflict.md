# Dual Systemd Service Conflict: `--replace` Ping-Pong Loop

## Symptom

Gateway restarts every ~5 minutes. Each restart is a clean `--replace takeover` (not a crash). No OOM, no error in logs. Service stays up for ~5 minutes then exits via SIGTERM and respawns. This cycle repeats indefinitely, creating 200+ restarts.

## Detection (Quick Check)

```bash
# Check BOTH levels — a hermes service on either means a conflict
systemctl list-units --type=service | grep hermes
systemctl --user list-units --type=service | grep hermes
```

If both return an active or recently-active hermes service, you have the conflict.

**Confirm with restart counter:**
```bash
journalctl --user -u hermes-gateway.service | grep "restart counter" | tail -3
# If counter > 10: loop confirmed
```

## Log Signature

gateway.log contains entries alternating between `parent_pid=1` (system systemd) and `parent_pid=1219` (user systemd) every ~5 minutes:

```
# From system-level service (parent_pid=1)
18:47:07 WARNING gateway.run: Shutdown context: signal=SIGTERM under_systemd=yes parent_pid=1 ...
18:47:07 INFO  gateway.run: Received SIGTERM as a planned --replace takeover — exiting cleanly

# From user-level service (parent_pid=1219) — 8 seconds later
18:47:15 WARNING gateway.run: Shutdown context: signal=SIGTERM under_systemd=yes parent_pid=1219 ...
18:47:15 INFO  gateway.run: Received SIGTERM as a planned --replace takeover — exiting cleanly

# Repeats every ~5 minutes:
18:52:17 parent_pid=1
18:52:24 parent_pid=1219
18:57:26 parent_pid=1
18:57:33 parent_pid=1219
...
```

## Root Cause Mechanism

| Component | Level | Restart Policy | ExecStart |
|-----------|-------|---------------|-----------|
| `hermes-nanxing.service` | **System** (PID 1) | `Restart=on-failure` | `... gateway run --replace` |
| `hermes-gateway.service` | **User** (PID 1219) | `Restart=always` | `... gateway run --replace` |

The cycle:
1. Service A (system) starts → `--replace` sends SIGTERM to existing Service B (user)
2. Service B exits cleanly → `Restart=always` → Service B respawns → `--replace` sends SIGTERM to Service A
3. Service A exits → `Restart=on-failure` (exit is clean but may be classified as failure depending on signal context) → respawns after systemd backoff delay (~5 min)
4. GOTO step 1

The `Restart=always` on user-level service means it **never stops trying**, so the loop never ends. The `Restart=on-failure` on system-level service also eventually restarts after backoff, leading to the alternating pattern.

## Fix

```bash
# 1. Identify which service to keep (typically the user-level one)
sudo systemctl disable --now hermes-nanxing.service

# 2. Verify only one service remains
systemctl --user status hermes-gateway.service --no-pager
systemctl list-units --type=service | grep hermes  # should show none or inactive

# 3. Optional: remove --replace from the surviving service's ExecStart
# (only needed if no other instance exists to conflict with)
systemctl --user show hermes-gateway.service --property=ExecStart

# 4. Monitor for 10+ minutes — no restart should occur
journalctl --user -u hermes-gateway.service --since "5 min ago" | grep -c "restart counter"
```

## Prevention

When deploying a new Hermes instance:
1. Decide ONE systemd level (system or user) — never both
2. If the old system-level service exists (e.g., `hermes-nanxing.service`), explicitly disable it before starting the user-level service
3. Audit existing services before making any change: `systemctl list-unit-files | grep hermes`

## Case History

- **Server**: 南星 (VM-0-8-ubuntu, 1.12.253.209)
- **Date**: 2026-05-28
- **Restart counter at detection**: 200 (user-level journal)
- **Root cause**: Two services installed at different times without disabling the old one
- **alerts.log**: `MetaBot resurrected PID=3624487, killing...` — actually caused by systemd auto-restart, not MetaBot
