# SSH 双密钥替补通道（2026-06-16 微光故障教训）

## 问题

微光→南星 SSH 因单密钥临时不可用（文件丢失/权限异常）导致替补运维通道完全失效。
南星飞书失联时，微光无法 SSH 介入诊断，只能靠老唐手动操作星火(Codex)。

## 根因

微光有两个可连南星的密钥（`id_ed25519` + `id_nanxing`），公钥均已配置在南星 `authorized_keys`，
但微光 SSH config 只配了 `id_ed25519` 一个 IdentityFile。单点故障。

## 修复：双密钥 + 双用户别名

```ssh-config
# 微光 /root/.ssh/config
Host nanxing
    HostName 1.12.253.209
    User root
    IdentityFile /root/.ssh/id_ed25519
    IdentityFile /root/.ssh/id_nanxing      # ← 备用密钥
    StrictHostKeyChecking no
    ServerAliveInterval 30
    ServerAliveCountMax 3

Host nanxing-agent
    HostName 1.12.253.209
    User agentuser                           # ← 运维 Hermes 的正确用户
    IdentityFile /root/.ssh/id_ed25519
    IdentityFile /root/.ssh/id_nanxing
    StrictHostKeyChecking no
    ServerAliveInterval 30
    ServerAliveCountMax 3
```

**原则**：
- 至少配置 2 个 IdentityFile，任一可用即能连
- 提供 root 和 agentuser 两个别名，按需选择
- `ServerAliveInterval=30` 防长连接断开

## 验证

```bash
ssh nanxing 'echo root_OK'
ssh nanxing-agent 'echo agent_OK'
```
