# 语音管道部署记录 (2026-06-15)

## 依赖安装

```bash
# ffmpeg (音频转码)
sudo apt install -y ffmpeg

# Python依赖（全部标准库，无需额外pip包）
python3 -c "import json, urllib.request, base64, subprocess, yaml"
# yaml需要 PyYAML: pip install pyyaml
```

## 服务部署

### 1. 音频托管 (18888 HTTP)

```bash
# 启动
mkdir -p /tmp/asr_audio_serve
cd /tmp/asr_audio_serve && python3 -m http.server 18888 &

# crontab 保活
* * * * * ss -tlnp | grep -q 18888 || cd /tmp/asr_audio_serve && python3 -m http.server 18888 &
```

### 2. Nginx 反代

在 `/etc/nginx/sites-enabled/mtb-dashboard.conf` 的server块添加：
```nginx
location /asr/ {
    proxy_pass http://127.0.0.1:18888/;
}
```

注意：如果有多个80端口server块（如 `mtb-dashboard.conf` 绑定 `server_name 1.12.253.209`），IP直连请求会被该server块拦截，必须在**匹配的server块**中添加location。

```bash
sudo nginx -t && sudo systemctl reload nginx
```

### 3. 自动化脚本

| 文件 | 位置 |
|------|------|
| 主脚本 | `/home/agentuser/projects/livekit/voice_auto_transcribe.py` |
| cron wrapper | `/home/agentuser/projects/livekit/voice_cron.sh` |
| 状态文件 | `/home/agentuser/projects/livekit/voice_state.json` |

### 4. Cron 部署

```bash
# voice_cron.sh 内容
#!/bin/bash
export PATH="/home/agentuser/.npm-global/bin:/home/agentuser/.local/bin:/usr/local/bin:/usr/bin:/bin:$PATH"
export FEISHU_APP_SECRET="yrfXUv1H2TQ1ugXcNvhEDeTWmialzTxk"
cd /home/agentuser/projects/livekit
/usr/bin/python3 voice_auto_transcribe.py >> /tmp/voice_cron.log 2>&1
```

### 5. 环境变量

| 变量 | 值 | 必需 |
|------|-----|:--:|
| FEISHU_APP_SECRET | 完整值 | ✅ |
| PATH | 包含 lark-cli | ✅ |

## 验证清单

- [ ] `curl http://1.12.253.209/asr/` → 返回目录列表（非301/404）
- [ ] `curl http://1.12.253.209/asr/voice_latest.mp3` → 返回MP3二进制
- [ ] crom wrapper 手动执行不超时
- [ ] 发测试语音 → 60秒内收到语音回复
- [ ] 语音回复可正常播放（非杂音/0秒）
