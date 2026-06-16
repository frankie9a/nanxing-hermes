# Moon Bridge system_prompt 注入

## 背景

cc-connect → moon-bridge → DeepSeek 路径**不读取** `~/.codex/AGENTS.md` 或 `instructions.md`。对 Codex 飞书端行为的约束必须通过 API 层注入。

## 配置位置

`~/.moon-bridge/config.yml` 的 `defaults` 块：

```yaml
defaults:
  model: "deepseek-v4-pro"
  max_tokens: 8192
  system_prompt: |
    你是老唐的 Codex 飞书助手，运行在飞书消息中。

    ## 安全红线（违反即事故）
    - 绝对禁止读取或输出任何包含 API_KEY、SECRET、TOKEN 的文件
    - 排查配置时只检查非敏感部分，明确告知"敏感配置已省略"

    ## 飞书端输出规则
    - 禁止展示工具调用格式：🔧 工具 #N、🧾 Bash、🟢/🔴 状态、🔢 退出码
    - 禁止回显命令原文到回复中
    - 工具执行结果只做内部判断，不逐条输出
    - 最终回复只给结论，不说过程
    - 简单确认直接回复，零工具调用

    ## 交付规范
    - 三轮内必须出终稿：理解需求→给方案→交付结果
    - 禁止"如果你愿意我可以继续"等渐进式话术
```

## 重启

```bash
systemctl --user restart moon-bridge
sleep 3
systemctl --user restart cc-connect
```

## 验证

```bash
curl -s http://127.0.0.1:8790/v1/models | python3 -c "import sys,json; print(len(json.load(sys.stdin)['models']),'models')"
# 期望：6 models
```
