# mosh：高丢包跨国链路 SSH 替代方案

## 问题场景

南星（广州 1.12.253.209）→ 微光（新加坡 101.32.247.135）跨国链路 **20% 丢包**（ping 30 发 24 收）。SSH 虽有心跳保活（ServerAliveInterval 15s），但高丢包导致频繁 TCP 重传，表现为"间歇假死"——终端卡住几十秒后恢复。

## mosh 方案

mosh (Mobile Shell) 专为高延迟/丢包设计：
- **UDP 协议**：不依赖 TCP 重传，丢包只影响瞬时画面
- **本地回显**：按键立即显示，不等服务器确认
- **漫游支持**：IP 切换不断连

### 安装

```bash
# 两端都装
sudo apt install -y mosh
```

### 防火墙

mosh 使用 UDP 60000-61000 范围，需在**目标服务器**开放：

```bash
sudo ufw allow 60000:61000/udp comment 'mosh'
```

### 使用

```bash
# 替代 ssh，语法完全相同
mosh root@101.32.247.135

# SSH 配置中的 ServerAliveInterval 等参数 mosh 自动继承
```

## 验证结果（2026-06-16）

- 南星↔微光 mosh 1.4.0 部署完成
- 微光 ufw UDP 60000-61000 已开放
- 20% 丢包下 mosh 流畅，SSH 卡顿

## 限制

- 需要两端安装
- 不支持 X11 forwarding、端口转发
- 不替代 ssh 本身——mosh 通过 SSH 建立初始连接后切换到 UDP
