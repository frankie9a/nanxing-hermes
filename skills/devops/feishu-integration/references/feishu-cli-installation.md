# 飞书 CLI 安装与授权 — 详细参考

> 场景：在 Hermes Agent 环境中安装飞书 CLI，导入 25+ 飞书能力 skills
> 对应 SKILL：`hermes-production-ops` Section 12

---

## 环境检查

```bash
node --version    # v18+ 推荘
npm --version     # v9+ 推荘
python3 --version # v3.10+ 推荘
```

---

## 安装流程

### 1. 配置 npm 用户级全局目录

避免 `sudo npm install -g` 的权限问题：

```bash
mkdir -p ~/.npm-global
npm config set prefix '~/.npm-global'
export PATH="$HOME/.npm-global/bin:$PATH"
echo 'export PATH="$HOME/.npm-global/bin:$PATH"' >> ~/.bashrc
```

### 2. 安装飞书 CLI

```bash
npm install -g @larksuite/cli
lark-cli --version
```

### 3. 导入飞书能力 Skills

```bash
npx -y skills add https://open.feishu.cn --skill -y
```

导入后 skills 位于 `~/.agents/skills/lark-*`，共 25+ 个。

### 4. 绑定到 Hermes 应用

```bash
lark-cli config bind --source hermes --identity user-default
```

输出：
```json
{
  "app_id": "cli_xxx",
  "config_path": "/home/agentuser/.lark-cli/hermes/config.json",
  "identity": "user-default",
  "ok": true
}
```

### 5. 用户授权

**阻塞模式** (当前终端有交互能力)：
```bash
lark-cli auth login --recommend
# 会输出 verification_url，用户在浏览器打开授权
```

**非阻塞模式** (需要分步执行)：
```bash
# 第一步：获取 device_code
lark-cli auth login --no-wait --json

# 等用户完成授权后，第二步：
lark-cli auth login --device-code <code>
```

### 6. 生成二维码

**必须步骤**，`lark-cli` 要求必须生成二维码并展示给用户：

```bash
cd /tmp
lark-cli auth qrcode "<verification_url>" -o lark_auth_qrcode.png
```

⚠️ **关键限制**：`-o` 参数必须是相对路径，不能使用绝对路径。先 `cd` 到目标目录再执行。

### 7. 验证

```bash
lark-cli auth status
```

---

## 常见错误

| 错误 | 原因 | 解决 |
|------|------|------|
| `EACCES: permission denied` | npm 全局目录无写权限 | 使用 `~/.npm-global` 方案 |
| `unsafe output path` | `lark-cli auth qrcode` 使用了绝对路径 | `-o` 使用相对路径 |
| `config init is refused` | Hermes 环境已绑定，不能 `init --new` | 使用 `config bind` 而非 `config init` |
| `invalid chatid` (93006) | 企微 AI Bot 不能在群聊中主动发消息 | 企微仅用于被动回复 |

---

## 安装后可用能力

安装完成后，通过飞书 CLI 可以：
- 上传/下载云盘文件
- 创建/编辑/读取文档
- 操作多维表格
- 发送消息
- 管理日历/日程
- 操作审批流
- 等等

具体能力见导入的 skills 目录：`~/.agents/skills/lark-*`
