# API Key 轮换

## 适用场景
- Key 泄露（如在飞书消息中 cat .env 暴露）
- Key 到期或失效
- 定期轮换

## DeepSeek Key 轮换

### 1. 在 DeepSeek 后台生成新 Key
https://platform.deepseek.com → API Keys → 生成

### 2. 更新服务器（3 处）

```bash
# ① .env（供 systemd 和进程环境）
sed -i 's/^DEEPSEEK_API_KEY=.*/DEEPSEEK_API_KEY=新key/' /home/agentuser/.hermes/.env

# ② moon-bridge config（不支持 ${VAR}，必须硬编码）
sed -i 's/api_key: "sk-[^"]*"/api_key: "新key"/' /home/agentuser/.moon-bridge/config.yml

# ③ 重启
systemctl --user restart moon-bridge && sleep 2
systemctl --user restart cc-connect
```

### 3. 验证

```bash
curl -s http://127.0.0.1:8790/v1/responses \
  -H "Content-Type: application/json" \
  -d '{"model":"deepseek-v4-pro","input":"说一个字：好","max_output_tokens":5}' \
  | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('status'))"
# 期望：incomplete（非 FAIL/401）
```

## ⚠️ moon-bridge 不支持 ${VAR}

已验证：moon-bridge（Go 实现）不展开 config.yml 中的环境变量语法。必须硬编码，不能用 `${DEEPSEEK_API_KEY}`。
systemd EnvironmentFile 仅注入进程环境变量，不影响 config 文件中的 `${VAR}` 引用。

## 为什么是 3 处 .env + moon-bridge

- `~/.hermes/.env`：被 systemd moon-bridge.service 的 EnvironmentFile 加载，供进程环境
- `~/.moon-bridge/config.yml`：被 moon-bridge 直接读取，必须硬编码
- 两个都要更新，缺少一处 → 401
