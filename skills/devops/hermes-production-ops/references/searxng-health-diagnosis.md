# SearXNG Health Diagnosis Chain

A minimal, deterministic sequence to isolate SearXNG failure root cause — tested on Nanxing (101.32.247.135).

## 1. HTTP Liveness Check
```bash
curl -f -s -o /dev/null http://127.0.0.1:8888/health && echo "✅ OK" || echo "❌ FAIL"
```
- If fails: SearXNG is not responding at HTTP layer.

## 2. Container State Audit
```bash
sudo docker inspect searxng 2>/dev/null | jq -r '.[0].State.Status // "inspect failed"'
```
- Expected: `running`. If `exited`, check `.State.ExitCode` and `.State.Error`.

## 3. Startup Log Inspection
```bash
sudo docker logs searxng 2>&1 | tail -n 20
```
- Look for:
  - `bind_address: 0.0.0.0:8080` mismatch (must match Docker port mapping)
  - `settings.yml` parse errors
  - `Permission denied` on `/etc/searxng/settings.yml`

## 4. Config Binding Validation
```bash
sudo docker exec searxng cat /etc/searxng/settings.yml 2>/dev/null | grep -E "(bind_address|port|listen)"
```
- Must show `bind_address: 0.0.0.0:8080` (not `127.0.0.1` or `::1`).

## 5. Port Mapping Confirmation
```bash
sudo docker ps --format "table {{.Names}}\t{{.Ports}}" | grep searxng
```
- Must show `0.0.0.0:8888->8080/tcp` (host port 8888 → container port 8080).