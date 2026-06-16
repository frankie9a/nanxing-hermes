# 飞书 CLI 安装与授权

## 安装环境要求

- Node.js（npm/npx）已安装
- Python 3（部分功能需要）

## 安装步骤

### Step 1：安装 CLI

npm 全局安装需要写权限。如果当前用户没有 `/usr/lib/node_modules` 写权限，使用 `~/.npm-global` 方案：

```bash
# 创建用户级 npm 全局目录
mkdir -p ~/.npm-global
npm config set prefix '~/.npm-global'
export PATH="$HOME/.npm-global/bin:$PATH"
echo 'export PATH="$HOME/.npm-global/bin:$PATH"' >> ~/.bashrc

# 安装飞书 CLI
npm install -g @larksuite/cli

# 验证
lark-cli --version  # 应显示版本号，如 v1.0.41
```

### Step 2：导入飞书能力 Skills

```bash
npx -y skills add https://open.feishu.cn --skill -y
```

这会导入 25+ 个飞书能力 skills，包括 lark-drive, lark-doc, lark-sheets, lark-base, lark-im, lark-approval 等。

### Step 3：绑定到 Hermes 应用

```bash
lark-cli config bind --source hermes --identity user-default
```

身份策略选择：
- `bot-only`：仅机器人身份，更安全，但无法访问用户个人资源
- `user-default`：允许代理用户身份，可访问个人云盘、日历等。老唐选择此模式。

绑定后会输出 `app_id` 和 `config_path`。

### Step 4：用户授权

```bash
lark-cli auth login --recommend
```

此命令会输出一个授权 URL，需要用户在浏览器中打开完成 OAuth 授权。命令会阻塞等待，最长约 10 分钟。

**替代方案（非阻塞模式）**：
```bash
# 获取 device_code 和 verification_url
lark-cli auth login --no-wait --json

# 等用户完成授权后，再运行
lark-cli auth login --device-code <code>
```

### Step 5：生成二维码（必须步骤）

```bash
cd /tmp
lark-cli auth qrcode "<verification_url>" -o lark_auth_qrcode.png
```

⚠️ **关键限制**：`--output` 必须是当前目录下的相对路径，不能使用绝对路径如 `/tmp/xxx.png`。先 `cd` 到目标目录再执行。

### Step 6：验证登录状态

```bash
lark-cli auth status
```

## 常见问题

**问题 1：npm install -g 权限拒绝**
- 解决：使用 `~/.npm-global` 用户级目录方案，不要 sudo

**问题 2：lark-cli auth qrcode 报错 "unsafe output path"**
- 解决：`-o` 参数必须使用相对路径，先 `cd` 到目标目录

**问题 3：Hermes 上下文中的 config init 被拒绝**
- 原因：Hermes 环境已有绑定，不能直接 `config init --new`
- 解决：使用 `lark-cli config bind --source hermes` 绑定到现有应用
