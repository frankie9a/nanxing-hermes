#!/usr/bin/env python3
"""飞书语音 → 火山ASR 一键转写

用法:
  python3 asr_transcribe.py --msg-id om_x100b6dda...
  python3 asr_transcribe.py /path/to/audio.ogg
"""

import json, os, sys, time, uuid, urllib.request, subprocess, tempfile

API_KEY = os.environ.get("VOLCANO_ASR_KEY", "ba3d7a50-1710-42a6-b608-780277d86d3e")
APP_ID = os.environ["FEISHU_APP_ID"]
APP_SECRET = os.environ["FEISHU_APP_SECRET"]
SUBMIT_URL = "https://openspeech.bytedance.com/api/v3/auc/bigmodel/submit"
QUERY_URL = "https://openspeech.bytedance.com/api/v3/auc/bigmodel/query"
SERVE_DIR = "/tmp/asr_audio_serve"
AUDIO_BASE_URL = "http://1.12.253.209/asr"

os.makedirs(SERVE_DIR, exist_ok=True)


def get_feishu_token():
    req = urllib.request.Request(
        "https://open.feishu.cn/open-apis/auth/v3/tenant_access_token/internal",
        data=json.dumps({"app_id": APP_ID, "app_secret": APP_SECRET}).encode(),
        headers={"Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req))["tenant_access_token"]


def get_voice_file_key(message_id):
    token = get_feishu_token()
    req = urllib.request.Request(
        f"https://open.feishu.cn/open-apis/im/v1/messages/{message_id}",
        headers={"Authorization": f"Bearer {token}"})
    data = json.loads(urllib.request.urlopen(req))
    items = data.get("data", {}).get("items", [])
    if not items or items[0].get("msg_type") != "audio":
        raise ValueError(f"不是语音消息或消息不存在: {message_id}")
    body = items[0].get("body", {})
    inner = json.loads(body.get("content", "{}"))
    return inner["file_key"]


def download_audio(message_id, file_key):
    output = tempfile.NamedTemporaryFile(suffix=".ogg", delete=False)
    output.close()
    result = subprocess.run([
        "lark-cli", "im", "+messages-resources-download",
        "--message-id", message_id,
        "--file-key", file_key,
        "--type", "file",
        "--output", output.name
    ], capture_output=True, text=True, timeout=15)
    if not os.path.exists(output.name) or os.path.getsize(output.name) == 0:
        raise RuntimeError(f"下载失败: {result.stderr}")
    return output.name


def convert_to_mp3(ogg_path):
    mp3_path = os.path.join(SERVE_DIR, f"voice_{uuid.uuid4().hex[:8]}.mp3")
    subprocess.run([
        "ffmpeg", "-y", "-i", ogg_path,
        "-ac", "1", "-ar", "16000", "-sample_fmt", "s16",
        "-b:a", "64k", mp3_path
    ], capture_output=True, check=True)
    filename = os.path.basename(mp3_path)
    return mp3_path, f"{AUDIO_BASE_URL}/{filename}"


def submit_asr(audio_url):
    req_id = str(uuid.uuid4())[:8]
    body = {
        "user": {"uid": "hermes"},
        "audio": {"url": audio_url, "format": "mp3", "codec": "raw",
                  "rate": 16000, "bits": 16, "channel": 1},
        "request": {"model_name": "bigmodel", "enable_itn": True,
                    "enable_punc": True, "show_utterances": True}
    }
    req = urllib.request.Request(SUBMIT_URL, data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json", "x-api-key": API_KEY,
                 "X-Api-Resource-Id": "volc.seedasr.auc",
                 "X-Api-Request-Id": req_id, "X-Api-Sequence": "-1"})
    urllib.request.urlopen(req, timeout=15)
    return req_id


def query_result(req_id, max_wait=60):
    for i in range(max_wait):
        time.sleep(2)
        req = urllib.request.Request(QUERY_URL, data=b'{}',
            headers={"Content-Type": "application/json", "x-api-key": API_KEY,
                     "X-Api-Resource-Id": "volc.seedasr.auc",
                     "X-Api-Request-Id": req_id})
        result = json.loads(urllib.request.urlopen(req, timeout=10))
        status = result.get("status", "")
        if status == "done":
            return result["result"]["text"]
        elif status == "failed":
            raise RuntimeError(f"ASR失败: {json.dumps(result, ensure_ascii=False)}")
    raise TimeoutError("ASR超时")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("用法: python3 asr_transcribe.py --msg-id om_xxx")
        print("      python3 asr_transcribe.py /path/to/audio.ogg")
        sys.exit(1)

    if sys.argv[1] == "--msg-id":
        msg_id = sys.argv[2]
        print(f"[获取] file_key from {msg_id}...")
        file_key = get_voice_file_key(msg_id)
        print(f"[下载] {file_key}...")
        ogg_path = download_audio(msg_id, file_key)
    else:
        ogg_path = sys.argv[1]
        if not os.path.exists(ogg_path):
            print(f"文件不存在: {ogg_path}")
            sys.exit(1)

    print(f"[转换] {ogg_path} → MP3...")
    mp3_path, audio_url = convert_to_mp3(ogg_path)
    print(f"[URL] {audio_url}")

    print(f"[提交] 火山 ASR...")
    req_id = submit_asr(audio_url)

    print(f"[等待] 转写中...")
    text = query_result(req_id)

    print(f"\n✅ 转写完成: {text}")

    # 清理临时文件
    if sys.argv[1] == "--msg-id":
        os.unlink(ogg_path)
