# Claude-to-IM-skill 部署参考

## 部署记录（2026-05-28 南星服务器）

### 背景
用户要求部署 Codex CLI 接入飞书，实现两个飞书应用（CC-Bot-NX02、CC-Bot-Nx03）独立对接 Codex。

### 发现已有部署
检查时发现 `/opt/metabot/bots.json` 已存在，且配置了：
- CC-Bot-NX02: `engine: "codex"`, `model: "openai/gpt-5.4-mini"`
- CC-Bot-NX03: `engine: "codex"`, `model: "openai/gpt-5.4-mini"`

metabot 进程正在运行：`node /opt/metabot/src/index.ts`

### Claude-to-IM-skill 部署尝试

#### 依赖关系
- `claude-to-im-skill`（包装层）依赖 `Claude-to-IM`（核心仓库）
- 核心仓库路径：`file:../Claude-to-IM`（本地文件依赖）

#### 构建步骤
```bash
# 1. 克隆两个仓库
git clone https://github.com/op7418/Claude-to-IM.git /tmp/Claude-to-IM
git clone https://github.com/op7418/Claude-to-IM-skill.git /tmp/claude-to-im-skill

# 2. 构建核心仓库（需要先安装 typescript）
cd /tmp/Claude-to-IM && npm install && npm install typescript && npm run build

# 3. 构建 skill 包装层
cd /tmp/claude-to-im-skill && npm install && npm run build

# 4. 安装到 Codex skills 目录
mkdir -p ~/.codex/skills
cp -r /tmp/claude-to-im-skill ~/.codex/skills/claude-to-im
```

#### 配置要点
```bash
# 配置文件路径
~/.claude-to-im/config.env

# 关键配置项
CTI_RUNTIME=codex
CTI_DEFAULT_MODEL=gpt-5.4-mini
CTI_ENABLED_CHANNELS=feishu  # ← 必须设置！
CTI_FEISHU_APP_ID=cli_aa8eadc3a639dcb6
CTI_FEISHU_APP_SECRET=Z7WnbD3brcxXqJXtXXcuKf1TYKkmc56c
CTI_FEISHU_DOMAIN=feishu
```

#### 启动命令
```bash
OPENAI_API_KEY=$(jq -r '.OPENAI_API_KEY' ~/.codex/auth.json) \
  bash ~/.codex/skills/claude-to-im/scripts/daemon.sh start
```

#### 遇到的错误
1. **构建失败：`tsc: not found`**
   - 解决：`cd /tmp/Claude-to-IM && npm install typescript`

2. **启动失败：`No adapters started successfully`**
   - 根因：`CTI_ENABLED_CHANNELS` 未设置
   - 解决：添加 `CTI_ENABLED_CHANNELS=feishu`

3. **诊断脚本权限检查误报**
   - 现象：`doctor.sh` 报告 `config.env permissions are 600` 为 FAIL
   - 实际：权限确实是 600，诊断脚本解析问题
   - 不影响实际运行

### 最终状态
- Claude-to-IM Bridge: 已启动（PID: 3550599）
- 通道: feishu
- 运行状态: running: true

### 关键教训
1. 部署前必须先检查是否已有 metabot 部署
2. Claude-to-IM-skill 依赖核心仓库，需要同时克隆两个仓库
3. `CTI_ENABLED_CHANNELS=feishu` 是必需配置项
4. 诊断脚本的权限检查有 bug，不影响实际运行

### 参考链接
- Claude-to-IM GitHub: https://github.com/op7418/Claude-to-IM
- Claude-to-IM-skill GitHub: https://github.com/op7418/Claude-to-IM-skill
