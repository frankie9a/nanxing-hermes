# 南星→微光 SSH 间歇性假死：三层根治方案

## 症状

南星 `ssh root@101.32.247.135` 偶发超时（hang 住 10s+ 无返回），curl/HTTP 正常，老唐本地 VS Code SSH 正常。

## 根因

南星侧单向网络抖动，TCP 连接空闲后无心跳保活 → 连接僵死。

## 三层修复

### ① 南星侧 ~/.ssh/config（我直接改）

```bash
cat >> ~/.ssh/config << 'EOF'
Host 101.32.247.135
    ServerAliveInterval 15
    ServerAliveCountMax 3
    ConnectTimeout 10
    TCPKeepAlive yes
EOF
```

### ② 微光侧 sshd_config（通知微光执行）

```bash
sudo sed -i 's/^#ClientAliveInterval.*/ClientAliveInterval 15/' /etc/ssh/sshd_config
sudo sed -i 's/^#ClientAliveCountMax.*/ClientAliveCountMax 3/' /etc/ssh/sshd_config
sudo sed -i 's/^#TCPKeepAlive.*/TCPKeepAlive yes/' /etc/ssh/sshd_config
sudo systemctl reload sshd
```

### ③ 终极方案（SSH 物理不通时）

微光有 `hermes-web-ui :8648`，南星可直接通过 HTTP 调微光 Hermes Web API 执行命令，绕过 SSH。

## 降级策略（SSH 假死但未完全断开时）

```bash
# 不要卡在等待 SSH 返回，直接给老唐飞书发命令让他在 VS Code 终端执行
# 格式：一条命令跑完（备份→修改→验证），用 echo ✅/❌ 标记结果
```
