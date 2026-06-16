# config-guard 自动回滚 → Gateway 重启风暴

> 收录日期：2026-06-08 | 来源：微光 v0.16.0 Gateway 反复重启排障

## 症状

- Gateway 每 3-5 分钟重启一次
- 飞书端反复出现 "⚠️ Gateway shutting down"
- `journalctl -u hermes.service` 显示 `Main process exited, code=killed, status=9/KILL`
- 重启前日志：`Shutdown context: signal=SIGTERM under_systemd=yes`

## 根因链条

```
config-guard cron（每小时整点）
  → 检测 config.yaml 与 golden-config.yaml 差异（13 项 DRIFT）
  → 自动回滚 config.yaml 为旧 golden
  → 旧配置引发微信 rate limit / 模型 provider 错误
  → Gateway 崩溃 (exit code 1)
  → systemd Restart=on-failure 重启
  → 下次 config-guard cron 再次检测 → 再次回滚 → 死循环
```

### 三条并发问题叠加

| # | 问题 | 影响 |
|---|------|------|
| 1 | config-guard cron（Hermes 内部，job_id: bfd064b52862） | 每小时触发，检测 drift 后自动回滚 |
| 2 | golden config 路径不一致 | config-guard 读 `/root/.hermes/backups/golden-config.yaml`，但手动更新的是 `/root/.hermes/config.yaml.golden` |
| 3 | symlink-monitor cron | 触发 `systemctl --user restart hermes-gateway`，增加重启频率 |

## 诊断命令

```bash
# 1. 查看 config-guard cron
cat /root/.hermes/cron/jobs.json | python3 -c "
import sys, json
d = json.load(sys.stdin)
for j in d['jobs']:
    if 'config-guard' in str(j):
        print(json.dumps(j, indent=2))
"

# 2. 查看 config-guard 脚本中的 golden 路径
head -15 /root/.hermes/scripts/config-guard.py | grep GOLDEN

# 3. 对比两个 golden 文件
ls -la /root/.hermes/backups/golden-config.yaml
ls -la /root/.hermes/config.yaml.golden
diff <(md5sum /root/.hermes/backups/golden-config.yaml) <(md5sum /root/.hermes/config.yaml.golden)

# 4. 查看重启历史和 shutdown 原因
journalctl -u hermes.service --no-pager --since "30 min ago" \
  | grep -E "Shutdown context|exited|killed|FAILURE|Started"

# 5. 确认是否还有僵尸进程占端口
ps aux | grep "hermes.*gateway" | grep -v grep
ss -tln | grep 18789
```

## 修复步骤

```bash
# 1. 同步 golden config 到正确路径
cp /root/.hermes/config.yaml /root/.hermes/backups/golden-config.yaml

# 2. 删除 config-guard cron job
python3 -c "
import json
with open('/root/.hermes/cron/jobs.json') as f:
    data = json.load(f)
data['jobs'] = [j for j in data['jobs'] if 'config-guard' not in str(j)]
with open('/root/.hermes/cron/jobs.json', 'w') as f:
    json.dump(data, f, indent=2)
print(f'Remaining: {len(data[\"jobs\"])} jobs')
"

# 3. 删除 symlink-monitor cron（如果存在）
python3 -c "
import json
with open('/root/.hermes/cron/jobs.json') as f:
    data = json.load(f)
data['jobs'] = [j for j in data['jobs'] if 'symlink' not in str(j)]
with open('/root/.hermes/cron/jobs.json', 'w') as f:
    json.dump(data, f, indent=2)
"

# 4. 杀僵尸进程
kill -9 $(pgrep -f "hermes.*gateway") 2>/dev/null
rm -f /root/.hermes/gateway.lock /root/.hermes/gateway.pid

# 5. 确认 systemd service 使用 --replace
grep "ExecStart" /etc/systemd/system/hermes.service
# 确保包含 `--replace` 参数

# 6. 重启
systemctl daemon-reload
systemctl restart hermes.service
```

## 验证

```bash
# 等 3 分钟后确认无重启
sleep 180
journalctl -u hermes.service --no-pager --since "3 min ago" | grep -c "Started"
# 期望输出：0（无新启动）
```

## 预防

1. **config-guard 白名单必须覆盖平台配置变更**：`ALLOWED_DIFF_KEYS = {"model", "platform_toolsets", "_config_version"}`。删除 `platform_toolsets` 中某个平台是预期操作，不应触发回滚。
2. **config-guard 应仅告警不自动回滚**，或配置 `--dry-run` 模式
3. **golden config 路径统一**：config-guard 使用的路径必须在文档中显式标注。当前读取 `/root/.hermes/backups/golden-config.yaml`
4. **`--replace` 参数**：systemd `ExecStart` 必须包含 `--replace`，防止僵尸进程占端口
5. **cron job 审计**：定期检查 `jobs.json` 中是否有自毁型 cron（修改配置后触发重启）
6. **恢复 config-guard 前确认 golden 干净**：所有 golden 文件（`config.yaml.golden` + `backups/golden-config.yaml`）不得含有已删除的平台配置
