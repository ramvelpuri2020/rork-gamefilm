#!/usr/bin/env bash
# Video-support test against Google's Gemini API directly (generativelanguage.googleapis.com).
# Builds a synthetic clip where the number "42" flashes at second 3, then tries:
#   A) inline video (inline_data video/mp4)
#   B) fallback: 1 frame/second as inline_data JPEG parts with timestamps
# Model is overridable: GEMINI_MODEL=... bash backend/scripts/test_gemini_video.sh
# Run with the key in the environment:
#   rork env run -- bash backend/scripts/test_gemini_video.sh
set -uo pipefail

ENDPOINT="https://generativelanguage.googleapis.com/v1beta/models"
MODEL="${GEMINI_MODEL:-gemini-4-hydrogen}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if [ -z "${GEMINI_API_KEY:-}" ]; then
  echo "FAIL: GEMINI_API_KEY is not set"
  exit 1
fi

ffmpeg -y -loglevel error \
  -f lavfi -i "color=c=green:size=320x240:rate=10:duration=6" \
  -vf "drawtext=text='42':fontsize=72:fontcolor=white:x=(w-text_w)/2:y=(h-text_h)/2:enable='between(t,3,4)',colorchannelmixer=rr=1:gg=0.2:bb=0.2:enable='between(t,3,4)'" \
  -c:v libx264 -b:v 300k -pix_fmt yuv420p "$TMP/clip.mp4"
echo "test clip: $(wc -c < "$TMP/clip.mp4") bytes · model: $MODEL"

ask() { # $1 label, $2 parts json file
  echo "== $1 =="
  python3 - "$2" "$ENDPOINT" "$MODEL" <<'PY'
import json, os, sys, urllib.request, urllib.error
parts_file, endpoint, model = sys.argv[1], sys.argv[2], sys.argv[3]
parts = json.load(open(parts_file))
parts.insert(0, {"text": "A number flashes on screen at some point in this clip. Reply with only the number and the second it appears, like '42 at second 3'."})
payload = {"contents": [{"parts": parts}], "generationConfig": {"maxOutputTokens": 300, "temperature": 0}}
req = urllib.request.Request(f"{endpoint}/{model}:generateContent",
  data=json.dumps(payload).encode(),
  headers={"Content-Type": "application/json", "X-goog-api-key": os.environ["GEMINI_API_KEY"]})
try:
  with urllib.request.urlopen(req, timeout=180) as r:
    body = json.loads(r.read().decode())
    text = "".join(p.get("text", "") for p in body.get("candidates", [{}])[0].get("content", {}).get("parts", []))
    print("HTTP", r.status, "→", text.strip()[:300] or json.dumps(body)[:400])
except urllib.error.HTTPError as e:
    print("HTTP", e.code, e.read().decode()[:500])
except Exception as e:
    print("ERR", repr(e)[:300])
PY
}

# A) inline video
python3 - "$TMP" <<'PY'
import base64, json, sys
b64 = base64.b64encode(open(sys.argv[1] + "/clip.mp4", "rb").read()).decode()
json.dump([{"inline_data": {"mime_type": "video/mp4", "data": b64}}], open(sys.argv[1] + "/video_parts.json", "w"))
PY
ask "TEST A: inline video" "$TMP/video_parts.json"

# B) sampled frames fallback
mkdir -p "$TMP/frames"
ffmpeg -y -loglevel error -i "$TMP/clip.mp4" -vf "fps=1,scale=768:-2" -q:v 5 "$TMP/frames/frame_%02d.jpg"
python3 - "$TMP" <<'PY'
import base64, glob, json, os, sys
tmp = sys.argv[1]
parts = []
frames = sorted(glob.glob(tmp + "/frames/frame_*.jpg"))
for i, f in enumerate(frames):
    b64 = base64.b64encode(open(f, "rb").read()).decode()
    parts.append({"text": f"[frame at second {i}]"})
    parts.append({"inline_data": {"mime_type": "image/jpeg", "data": b64}})
json.dump(parts, open(tmp + "/frames_parts.json", "w"))
print("frames:", len(frames), "· bytes:", sum(os.path.getsize(f) for f in frames))
PY
ask "TEST B: sampled frames" "$TMP/frames_parts.json"
