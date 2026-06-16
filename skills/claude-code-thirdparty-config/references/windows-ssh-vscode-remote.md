# Windows SSH + VS Code Remote 配置陷阱

## Windows 特有的语法坑

| 操作 | ❌ 错误写法 | ✅ 正确写法 |
|------|-----------|-----------|
| 创建 .ssh 目录 | `mkdir ~/.ssh` 或 `mkdir "$env:USERPROFILE\.ssh"` | `md C:\Users\frankie\.ssh` |
| 生成密钥 | `ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519` | `ssh-keygen -t ed25519 -f C:\Users\frankie\.ssh\id_ed25519` |
| 无密码密钥 | `-N '""'` 或 `-N ""` | 交互式：提示时直接回车留空 |
| 读取文件 | `cat ~/.ssh/id_ed25519.pub` | `type C:\Users\frankie\.ssh\id_ed25519.pub` |
| PowerShell 变量 | `"$env:USERNAME:(R,W)"` 在 icacls 中 | 直接写用户名 `"frankie:(R,W)"` |

## VS Code SSH config 权限修复

VS Code Remote-SSH 对 `C:\Users\frankie\.ssh\config` 要求严格权限：

```
Bad owner or permissions on C:\\Users\\frankie/.ssh/config
```

修复：

```powershell
icacls C:\Users\frankie\.ssh\config /inheritance:r
icacls C:\Users\frankie\.ssh\config /grant:r "frankie:(R,W)"
```

## SSH Config 模板

`C:\Users\frankie\.ssh\config`：

```
Host tencent-ai
    HostName 175.178.101.91
    User frankietang
    IdentityFile C:\Users\frankie\.ssh\id_ed25519
```

## 密钥生成注意事项

- `ssh-keygen -t ed25519` 推荐 ED25519（比 RSA 更小更快）
- 交互式生成时，`Enter passphrase` 直接回车 = 无密码密钥
- 如果密钥有 passphrase，SSH 每次连接都会提示输入

## 文件传输方式

| 方式 | 操作 |
|------|------|
| VS Code 拖拽 | 连上 Remote 后直接拖文件到侧边栏 |
| SCP 上传 | `scp D:\文件 frankietang@175.178.101.91:~/` |
| SCP 下载 | `scp frankietang@175.178.101.91:~/文件 D:\` |
