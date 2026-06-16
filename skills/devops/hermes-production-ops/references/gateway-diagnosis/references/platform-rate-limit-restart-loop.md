# 平台限流触发重启链：完整诊断协议

## 触发条件

某平台适配器（如 weixin/wecom）持续被上游限流 → 内部重试耗尽 → gateway exit(1) → systemd 重启 → 循环

## 症状识别

- Gateway 进程存活时间 5-15 分钟
- `journalctl --user -u <service>` 出现 `Shutdown context: signal=SIGTERM`
- 重启计数器稳定递增（20+ 次/6h）
- 每次 shutdown 前紧邻 `ERROR gateway.platforms.<name>: send failed … rate limited`

## 诊断命令链

```bash
# 1. 确认非 OOM（dmesg 无 oom 记录）
dmesg | grep -i "oom\|killed process" | tail -5

# 2. 确认非双 service 冲突
systemctl list-units --type=service --all | grep hermes
systemctl --user list-units --type=service --all | grep hermes

# 3. 找 shutdown 根因
journalctl --user -u hermes-gateway.service --no-pager | grep -B3 "Shutdown context"

# 4. 统计平台限流频率
journalctl --user -u hermes-gateway.service --no-pager --since "24h ago" | grep -c "rate limited"

# 5. 确认重启计数器
journalctl --user -u hermes-gateway.service --no-pager | grep "restart counter" | tail -5
```

## 修复

```bash
# 禁用限流平台（weixin 示例 — 配置路径可能是嵌套的）
python3 -c "
import yaml
with open('/root/.hermes/config.yaml') as f:
    cfg = yaml.safe_load(f)
cfg['display']['platforms']['weixin']['enabled'] = False
with open('/root/.hermes/config.yaml', 'w') as f:
    yaml.dump(cfg, f, default_flow_style=False, allow_unicode=True, sort_keys=False)
"

# 重启 gateway
systemctl --user restart hermes-gateway.service

# 验证：重启计数器应不再增长
sleep 120
journalctl --user -u hermes-gateway.service --no-pager --since "5min ago" | grep -c "Scheduled restart"
```

## 预防原则

**仅启用实际使用的平台。** 凭证过期/被限流的闲置平台不会静默降级，会直接崩溃 gateway。微光只需要飞书时，weixin 必须 disabled。
