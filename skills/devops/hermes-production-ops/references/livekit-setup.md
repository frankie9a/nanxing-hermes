# LiveKit Agents 部署步骤

> 来源：2026-06-14~15 南星服务器实战部署

## 环境

- 服务器：南星（1.12.253.209，Ubuntu 22.04，4核/3.6GB）
- LiveKit Server：v1.13.1
- livekit-agents：v1.6.0

## 1. LiveKit Server 安装

```bash
# 下载（GitHub Releases，国内需用户手动或走微光）
curl -sL "https://github.com/livekit/livekit/releases/download/v1.13.1/livekit_1.13.1_linux_amd64.tar.gz" -o /tmp/livekit.tar.gz
tar -xzf /tmp/livekit.tar.gz -C /tmp
sudo mv /tmp/livekit-server /usr/local/bin/

# 生成密钥和配置
LIVEKIT_KEY=$(openssl rand -hex 16)
LIVEKIT_SECRET=$(openssl rand -hex 32)
mkdir -p ~/.livekit

cat > ~/.livekit/config.yaml << EOF
port: 7880
rtc:
  tcp_port: 7881
keys:
  ${LIVEKIT_KEY}: ${LIVEKIT_SECRET}
logging:
  level: info
EOF

# 保存凭证
echo "LIVEKIT_URL=ws://127.0.0.1:7880" > ~/.livekit/.env
echo "LIVEKIT_API_KEY=${LIVEKIT_KEY}" >> ~/.livekit/.env
echo "LIVEKIT_API_SECRET=${LIVEKIT_SECRET}" >> ~/.livekit/.env

# 启动（建议screen/tmux或systemd，不要占用终端）
livekit-server --config ~/.livekit/config.yaml &

# 验证
curl http://127.0.0.1:7880/  # 应返回 "OK"
```

## 2. Python依赖安装

```bash
# 创建venv
python3 -m venv ~/livekit-venv
source ~/livekit-venv/bin/activate

# 核心库（通过微光）
ssh root@101.32.247.135 "pip3 download livekit-agents -d /tmp/livekit-pkgs/"
scp -r root@101.32.247.135:/tmp/livekit-pkgs/ /tmp/livekit-pkgs/
pip install --no-index --find-links /tmp/livekit-pkgs/ livekit-agents

# 插件（通过微光）
ssh root@101.32.247.135 "pip3 download livekit-plugins-openai livekit-plugins-deepgram livekit-plugins-silero -d /tmp/livekit-plugins/"
scp -r root@101.32.247.135:/tmp/livekit-plugins/ /tmp/livekit-plugins/
pip install --no-index --find-links /tmp/livekit-plugins/ livekit-plugins-openai livekit-plugins-deepgram livekit-plugins-silero

# MiniMax TTS + Turn Detector
ssh root@101.32.247.135 "pip3 download livekit-plugins-minimax-ai livekit-plugins-turn-detector -d /tmp/livekit-voice-plugins/"
scp -r root@101.32.247.135:/tmp/livekit-voice-plugins/ /tmp/livekit-voice-plugins/
pip install --no-index --find-links /tmp/livekit-voice-plugins/ livekit-plugins-minimax-ai livekit-plugins-turn-detector
```

## 3. Turn Detector模型

```bash
# 微光下载量化模型（158MB，含中文支持的ONNX版）
ssh root@101.32.247.135 "python3 -c \"
from huggingface_hub import hf_hub_download
for f in ['model_quantized.onnx', 'tokenizer.json', 'config.json', 'ort_config.json', 'vocab.json']:
    hf_hub_download('livekit/turn-detector', f, local_dir='/tmp/turn-detector-model')
\" "
scp -r root@101.32.247.135:/tmp/turn-detector-model/ /tmp/turn-detector-model/

# 放入HF缓存
mkdir -p ~/.cache/huggingface/hub/models--livekit--turn-detector/snapshots/main/
cp /tmp/turn-detector-model/*.onnx ~/.cache/huggingface/hub/models--livekit--turn-detector/snapshots/main/
cp /tmp/turn-detector-model/*.json ~/.cache/huggingface/hub/models--livekit--turn-detector/snapshots/main/
```

## 4. API验证

```python
from livekit import api
import asyncio

async def verify():
    lk = api.LiveKitAPI("http://127.0.0.1:7880", KEY, SECRET)
    
    # 列房间
    rooms = await lk.room.list_rooms(api.ListRoomsRequest())
    print(f"✅ {len(rooms.rooms)}个房间")
    
    # 创房间
    await lk.room.create_room(api.CreateRoomRequest(name="test"))
    
    # 生成Token
    token = api.AccessToken(KEY, SECRET) \
        .with_identity("agent-test") \
        .with_grants(api.VideoGrants(room_join=True, room="test")) \
        .to_jwt()
    print(f"✅ Token: {token[:50]}...")
    
    await lk.aclose()

asyncio.run(verify())
```

## 5. 组件就绪状态

| 组件 | 方案 | 依赖 |
|------|------|------|
| VAD | Silero（本地） | ✅ |
| TTS | MiniMax（微光key复用） | ✅ |
| Turn Detector | 量化ONNX 158MB | ✅ |
| LLM | 微光M3 / 南星DP | ✅ |
| STT | 飞书ASR / Gladia | 待选型 |
