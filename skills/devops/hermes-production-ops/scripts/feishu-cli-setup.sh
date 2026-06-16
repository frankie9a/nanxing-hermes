#!/bin/bash
# 飞书 CLI 自动安装脚本
# 用于 Hermes Agent 环境快速部署飞书 CLI 和相关 skills
set -euo pipefail

NPM_GLOBAL="$HOME/.npm-global"
HERMES_HOME="${HERMES_HOME:-$HOME/.hermes}"

echo "=== 飞书 CLI 安装脚本 ==="

# 1. 检查 Node.js
if ! command -v node &>/dev/null; then
    echo "错误: 未找到 Node.js，请先安装 Node.js"
    exit 1
fi
NODE_VER=$(node --version)
echo "Node.js 版本: $NODE_VER"

# 2. 配置 npm 用户级全局目录
if [ ! -d "$NPM_GLOBAL" ]; then
    echo "创建 npm 用户级全局目录..."
    mkdir -p "$NPM_GLOBAL"
fi

npm config set prefix "$NPM_GLOBAL"
export PATH="$NPM_GLOBAL/bin:$PATH"

# 添加到 .bashrc（如果尚未添加）
if ! grep -q "$NPM_GLOBAL/bin" "$HOME/.bashrc" 2>/dev/null; then
    echo "export PATH=\"$NPM_GLOBAL/bin:\$PATH\"" >> "$HOME/.bashrc"
    echo "已将 $NPM_GLOBAL/bin 添加到 PATH"
fi

# 3. 安装飞书 CLI
echo "安装 @larksuite/cli ..."
npm install -g @larksuite/cli

# 4. 验证安装
if ! command -v lark-cli &>/dev/null; then
    echo "错误: lark-cli 安装失败"
    exit 1
fi

CLI_VER=$(lark-cli --version)
echo "飞书 CLI 安装成功: $CLI_VER"

# 5. 导入飞书能力 Skills
echo "导入飞书能力 skills ..."
npx -y skills add https://open.feishu.cn --skill -y

# 6. 验证 skills
SKILL_COUNT=$(find "$HOME/.agents/skills" -maxdepth 1 -name 'lark-*' | wc -l)
echo "导入了 $SKILL_COUNT 个飞书能力 skills"

echo ""
echo "=== 安装完成 ==="
echo "接下来请运行以下命令完成绑定和授权:"
echo ""
echo "1. 绑定到 Hermes 应用:"
echo "   lark-cli config bind --source hermes --identity user-default"
echo ""
echo "2. 登录授权:"
echo "   lark-cli auth login --recommend"
echo ""
echo "3. 验证状态:"
echo "   lark-cli auth status"
echo ""
echo "注意: auth login 会输出授权 URL，需要用户在浏览器中完成 OAuth 授权。"
