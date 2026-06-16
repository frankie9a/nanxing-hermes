# state.db 损坏恢复 SOP

> 南星 · 2026-06-11 实战验证

## 症状识别

```bash
# 正常
$ file ~/.hermes/state.db
SQLite 3.x database, last written using SQLite version 3045001, database pages 8371

# 损坏
$ file ~/.hermes/state.db
ASCII text, with no line terminators  # 或 "data" 或其他非 SQLite
```

agent.log 特征：
```
gateway.run: SQLite session store not available: file is not a database
gateway.run: Exiting with code 1
```

## 恢复流程

### Step 1：保留现场（三份 bad 文件）

```bash
cd ~/.hermes
cp state.db state.db.broken.bak.$(date +%s)
cp state.db-shm state.db-shm.broken.bak.$(date +%s) 2>/dev/null
cp state.db-wal state.db-wal.broken.bak.$(date +%s) 2>/dev/null
```

### Step 2：列出可用备份

```bash
ls -lt state.db.bak.* | head -5
# 正常大小 ≥ 30MB
```

### Step 3：恢复到最近正常备份

```bash
cp state.db.bak.<timestamp> state.db
```

### Step 4：恢复后验证

```bash
file state.db  # 必须显示 "SQLite 3.x database"
stat -c%s state.db  # 必须 ≥ 30MB
```

### Step 5：重启

```bash
systemctl --user restart hermes-gateway
```

## 预防措施

### 每日大小自检 cron

```bash
# no_agent 模式，每天凌晨 3:00
[ $(stat -c%s /home/agentuser/.hermes/state.db) -lt 1000000 ] && \
  echo "$(date) ALERT: state.db <1MB" >> /home/agentuser/.hermes/logs/state-db-audit.log
```

### 自动备份增强

当前已备份 `state.db`。建议每月额外保留一份脱机 copy 到微光或本地。

## 恢复后清理

```bash
# 删现场备份（恢复成功后）
rm state.db.broken.bak.* 2>/dev/null
# 保留 .bak.* 备份（不要删——那是防线）
```

## 实战记录

2026-06-11：`state.db` 变成 69 字节 `ls -la /proc/125631/fd` 输出。可能根因：hermes 异常退出时文件描述符未正确关闭。从 5/26 备份（34MB）恢复，5 分钟内飞书通讯恢复。
