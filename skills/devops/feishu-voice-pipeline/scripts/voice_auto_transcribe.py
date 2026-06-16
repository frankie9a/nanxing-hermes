#!/usr/bin/env python3
"""飞书语音 → 豆包ASR → DeepSeek推理 → MiniMax TTS → 飞书语音回复
双边语音管道 | cronjob 每分钟检查

依赖环境变量: FEISHU_APP_SECRET
依赖pip: pyyaml (用于读取moon-bridge配置)
"""
import subprocess, json, os, time, uuid, urllib.request, base64
from datetime import datetime

# === 配置 ===
CHAT_ID = "oc_10df6dd3fd3f5078c4af797b85d63d18"
STATE_FILE = "/home/agentuser/projects/livekit/voice_state.json"
ASR_SERVE_DIR = "/tmp/asr_audio_serve"
VOLC_KEY = "ba3d7a50-1710-42a6-b608-780277d86d3e"
AUDIO_BASE_URL = "http://1.12.253.209/asr"
MINIMAX_KEY = "${MINIMAX_KEY}"  # 替换为实际key
DEEPSEEK_KEY = None

os.makedirs(ASR_SERVE_DIR, exist_ok=True)

# === 状态 ===
def load_state():
    if os.path.exists(STATE_FILE):
        with open(STATE_FILE) as f:
            return json.load(f)
    return {"last_processed_msg_id": "", "processed": []}

def save_state(state):
    state["processed"] = state["processed"][-50:]
    with open(STATE_FILE, "w") as f:
        json.dump(state, f, indent=2)

# === 飞书 ===
def get_feishu_token():
    app_id = "cli_a93ba58d92ba9cc6"
    app_secret = os.environ["FEISHU_APP_SECRET"]
    req = urllib.request.Request(
        "https://open.feishu.cn/open-apis/auth/v3/tenant_access_token/internal",
        data=json.dumps({"app_id": app_id, "app_secret": app_secret}).encode(),
        headers={"Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req, timeout=10).read())["tenant_access_token"]

def get_recent_messages():
    result = subprocess.run(
        ["/home/agentuser/.npm-global/bin/lark-cli", "im", "+chat-messages-list",
         "--chat-id", CHAT_ID, "--page-size", "10", "--json"],
        capture_output=True, text=True, timeout=15)
    return json.loads(result.stdout).get("data", {}).get("messages", [])

def get_message_detail(msg_id):
    """调飞书开放API获取语音消息的file_key（lark-cli不返回body）"""
    token = get_feishu_token()
    req = urllib.request.Request(
        f"https://open.feishu.cn/open-apis/im/v1/messages/{msg_id}",
        headers={"Authorization": f"Bearer {token}"})
    data = json.loads(urllib.request.urlopen(req, timeout=10).read())
    items = data.get("data", {}).get("items", [])
    if items:
        return json.loads(items[0].get("body", {}).get("content", "{}"))
    return {}

def download_voice(msg_id, file_key):
    result = subprocess.run(
        ["/home/agentuser/.npm-global/bin/lark-cli", "im", "+messages-resources-download",
         "--message-id", msg_id, "--file-key", file_key,
         "--type", "file", "--output", "./voice_auto.ogg", "--json"],
        capture_output=True, text=True, timeout=15, cwd=ASR_SERVE_DIR)
    if result.stdout:
        data = json.loads(result.stdout)
        if data.get("ok"):
            return data["data"]["saved_path"]
    return None

def send_voice_reply(mp3_bytes, reply_to_msg_id):
    """上传MP3（声明为opus）并发送audio消息"""
    token = get_feishu_token()
    boundary = f"----Boundary{uuid.uuid4().hex[:16]}"
    body = (
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"file_type\"\r\n\r\n"
        f"opus\r\n"
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"file_name\"\r\n\r\n"
        f"reply.opus\r\n"
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"reply.opus\"\r\n"
        f"Content-Type: application/octet-stream\r\n\r\n"
    ).encode() + mp3_bytes + f"\r\n--{boundary}--\r\n".encode()

    req = urllib.request.Request("https://open.feishu.cn/open-apis/im/v1/files",
        data=body, headers={"Authorization": f"Bearer {token}",
        "Content-Type": f"multipart/form-data; boundary={boundary}"})
    data = json.loads(urllib.request.urlopen(req, timeout=15).read())
    file_key = data.get("data", {}).get("file_key", "")
    if not file_key:
        return False

    msg = json.dumps({
        "receive_id": CHAT_ID,
        "msg_type": "audio",
        "content": json.dumps({"file_key": file_key})
    })
    req2 = urllib.request.Request(
        "https://open.feishu.cn/open-apis/im/v1/messages?receive_id_type=chat_id",
        data=msg.encode(), headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
    result = json.loads(urllib.request.urlopen(req2, timeout=15).read())
    return result.get("code") == 0

# === 音频 ===
def convert_to_mp3(ogg_path):
    mp3_name = f"voice_{uuid.uuid4().hex[:8]}.mp3"
    mp3_path = os.path.join(ASR_SERVE_DIR, mp3_name)
    subprocess.run(["ffmpeg", "-y", "-i", ogg_path,
        "-ac", "1", "-ar", "16000", "-sample_fmt", "s16",
        "-b:a", "64k", mp3_path], capture_output=True, check=True)
    return mp3_name

def transcribe_volcengine(mp3_filename):
    """火山ASR — 注意：响应无status字段，直接检查result.text"""
    audio_url = f"{AUDIO_BASE_URL}/{mp3_filename}"
    req_id = str(uuid.uuid4())[:8]
    body = {"user": {"uid": "hermes-auto"},
        "audio": {"url": audio_url, "format": "mp3", "codec": "raw",
                  "rate": 16000, "bits": 16, "channel": 1},
        "request": {"model_name": "bigmodel", "enable_itn": True,
                    "enable_punc": True, "show_utterances": False}}

    urllib.request.urlopen(urllib.request.Request(
        "https://openspeech.bytedance.com/api/v3/auc/bigmodel/submit",
        data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json", "x-api-key": VOLC_KEY,
                 "X-Api-Resource-Id": "volc.seedasr.auc",
                 "X-Api-Request-Id": req_id, "X-Api-Sequence": "-1"}), timeout=15)

    for _ in range(15):
        time.sleep(2)
        qreq = urllib.request.Request(
            "https://openspeech.bytedance.com/api/v3/auc/bigmodel/query",
            data=b'{}', headers={"Content-Type": "application/json", "x-api-key": VOLC_KEY,
            "X-Api-Resource-Id": "volc.seedasr.auc", "X-Api-Request-Id": req_id})
        result = json.loads(urllib.request.urlopen(qreq, timeout=10).read())
        status = result.get("status", "")
        text = result.get("result", {}).get("text", "").strip()
        if status == "done" or text:
            return text if text else "(empty)"
        if status == "failed":
            return "(failed)"
    return "(timeout)"

# === LLM ===
def get_deepseek_key():
    global DEEPSEEK_KEY
    if DEEPSEEK_KEY:
        return DEEPSEEK_KEY
    import yaml
    with open("/home/agentuser/.moon-bridge/config.yml") as f:
        cfg = yaml.safe_load(f)
    DEEPSEEK_KEY = cfg["providers"]["deepseek"]["api_key"]
    return DEEPSEEK_KEY

def llm_reply(text):
    body = {
        "model": "deepseek-chat",
        "messages": [
            {"role": "system", "content": "你是蓝心，老唐的语音助手。用口语化的中文简短回复，控制在2句话以内。语气友好自然。"},
            {"role": "user", "content": text}
        ],
        "max_tokens": 150,
        "temperature": 0.7
    }
    req = urllib.request.Request("https://api.deepseek.com/v1/chat/completions",
        data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json", "Authorization": f"Bearer {get_deepseek_key()}"})
    resp = urllib.request.urlopen(req, timeout=20)
    return json.loads(resp.read())["choices"][0]["message"]["content"]

# === TTS ===
def minimax_tts(text):
    """MiniMax TTS — model必须是speech-01-hd"""
    body = {
        "model": "speech-01-hd",
        "text": text,
        "stream": False,
        "voice_setting": {"voice_id": "male-qn-qingse", "speed": 1.0, "vol": 1.0, "pitch": 0},
        "audio_setting": {"sample_rate": 32000, "format": "mp3", "channel": 1}
    }
    req = urllib.request.Request("https://api.minimaxi.com/v1/t2a_v2",
        data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json", "Authorization": f"Bearer {MINIMAX_KEY}"})
    resp = urllib.request.urlopen(req, timeout=30)
    data = json.loads(resp.read())
    if data.get("base_resp", {}).get("status_code") == 0:
        return base64.b64decode(data["data"]["audio"])
    return None

# === 主流程 ===
def main():
    state = load_state()
    messages = get_recent_messages()

    new_audio = []
    for msg in messages:
        mid = msg.get("message_id", "")
        if (msg.get("msg_type") == "audio" and
            mid != state["last_processed_msg_id"] and
            mid not in state["processed"]):
            new_audio.append(msg)

    if not new_audio:
        return

    print(f"[{datetime.now()}] {len(new_audio)} new voice(s)")

    for msg in new_audio:
        mid = msg["message_id"]
        try:
            detail = get_message_detail(mid)
            file_key = detail.get("file_key", "")
            if not file_key:
                continue

            ogg_path = download_voice(mid, file_key)
            if not ogg_path:
                continue

            mp3_name = convert_to_mp3(ogg_path)
            text = transcribe_volcengine(mp3_name)
            print(f"  [{mid}] ASR: {text}")

            reply_text = llm_reply(text)
            print(f"  [{mid}] LLM: {reply_text}")

            mp3_bytes = minimax_tts(reply_text)
            if mp3_bytes:
                ok = send_voice_reply(mp3_bytes, mid)
                print(f"  [{mid}] Voice {'OK' if ok else 'FAIL'}")

            state["last_processed_msg_id"] = mid
            state["processed"].append(mid)

            try:
                os.unlink(ogg_path)
            except:
                pass

        except Exception as e:
            print(f"  [{mid}] Error: {e}")

    save_state(state)

if __name__ == "__main__":
    main()
