# 双向互保：南星 ↔ 微光 远程健康巡检

## 部署状态 (2026-06-08)

### 微光 → 南星
- **脚本**: `/root/.hermes/scripts/nanxing-health-check.sh`
- **调度**: 微光 crontab `*/5 * * * *`
- **检查**: SSH 连通行、hermes 软链、Gateway 进程
- **自愈**: 软链丢失自动重建，Gateway 挂掉自动重启

### 南星 → 微光
- **脚本**: `/home/agentuser/.hermes/scripts/weiguang-health-check.py`
- **调度**: Hermes cron job `70ccd3d940ab` `*/5 * * * *` (no_agent)
- **检查**: SSH 连通行、Hermes 进程、Claude Code 进程、磁盘
- **告警**: 仅在异常时输出，飞书推送给老唐

## 巡检脚本

### 微光 → 南星 (`nanxing-health-check.sh`)
```bash
#!/bin/bash
# SSH 连通性 → Hermes 软链 → Gateway 进程
# 异常自动恢复，日志: /var/log/nanxing-health-check.log
```

### 南星 → 微光 (`weiguang-health-check.py`)
```python
# SSH → Hermes pgrep → Claude Code pgrep → 磁盘 df
# 仅异常输出 (cron 静默模式)
```

## 部署命令

```bash
# 微光端部署
cat > /root/.hermes/scripts/nanxing-health-check.sh << 'EOF'
... (完整脚本见部署时版本)
EOF
chmod +x /root/.hermes/scripts/nanxing-health-check.sh
(crontab -l; echo '*/5 * * * * /bin/bash /root/.hermes/scripts/nanxing-health-check.sh') | crontab -

# 南星端部署
hermes cron create \
  --name "南星→微光 远程健康巡检" \
  --script weiguang-health-check.py \
  --schedule "*/5 * * * *" \
  --no-agent \
  --deliver origin
```
