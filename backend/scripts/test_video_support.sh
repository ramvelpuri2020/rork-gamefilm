#!/usr/bin/env bash
# FIRST-STEP TEST for the AI insights spec: does ai.hackclub.com accept VIDEO
# input for google/gemini-4-hydrogen, or do we need the sampled-frames fallback?
#
# Builds a synthetic clip with ffmpeg where the number "42" flashes on screen at
# second 3 (something only video can answer), then tries:
#   A) inline video (OpenAI-style video_url data URL)
#   B) fallback: 1 frame/second extracted and sent as ordered image_url parts
#
# Reads the key from HACKCLUB_AI_KEY in the environment. Run with:
#   rork env run -- bash backend/scripts/test_video_support.sh
set -uo pipefail

ENDPOINT="https://ai.hackclub.com/proxy/v1/chat/completions"
MODEL="${GF_MODEL:-google/gemini-4-hydrogen}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if [ -z "${HACKCLUB_AI_KEY:-}" ]; then
  echo "FAIL: HACKCLUB_AI_KEY is not set"
  exit 1
fi

# --- Build the test clip: 6s, at t=3..4 the screen turns red and shows "42" ---
ffmpeg -y -loglevel error \
  -f lavfi -i "color=c=green:size=320x240:rate=10:duration=6" \
  -vf "drawtext=text='42':fontsize=72:fontcolor=white:x=(w-text_w)/2:y=(h-text_h)/2:enable='between(t,3,4)',colorchannelmixer=rr=1:gg=0.2:bb=0.2:enable='between(t,3,4)'" \
  -c:v libx264 -b:v 300k -pix_fmt yuv420p "$TMP/clip.mp4"
echo "test clip: $(wc -c < "$TMP/clip.mp4") bytes"

ask() { # $1 = label, $2 = json content parts file
  local code body
  code=$(python3 - "$2" <<'PY'
import json, os, sys, urllib.request
parts = json.load(open(sys.argv[1]))
parts.insert(0, {"type": "text", "text":
  "A number flashes on screen at some point in this clip. Reply with only the number and the second it appears, like '42 at second 3'."})
payload = {
  "model": os.environ["GF_MODEL"],
  "messages": [{"role": "user", "content": parts}],
  "max_tokens": 300,
}
req = urllib.request.Request(os.environ["GF_ENDPOINT"], data=json.dumps(payload).encode(),
  headers={"Content-Type": "application/json", "Authorization": "Bearer " + os.environ["HACKCLUB_AI_KEY"]})
try:
  with urllib.request.urlopen(req, timeout=120) as r:
    body = r.read().decode()
    print(r.status)
    print(body[:1200])
except urllib.error.HTTPError as e:
  print(e.code)
  print(e.read().decode()[:800])
except Exception as e:
  print("ERR")
  print(repr(e)[:400])
PY
  )
  echo "== $1 =="
  echo "$code"
}

# --- A) inline video ---
python3 - "$TMP" <<'PY'
import base64, json, sys
b64 = base64.b64encode(open(sys.argv[1] + "/clip.mp4", "rb").read()).decode()
json.dump([{"type": "video_url", "video_url": {"url": "data:video/mp4;base64," + b64}}],
          open(sys.argv[1] + "/video_parts.json", "w"))
PY
GF_ENDPOINT="$ENDPOINT" GF_MODEL="$MODEL" ask "TEST A: inline video (video_url)" "$TMP/video_parts.json" | tee "$TMP/a.txt"

# --- B) sampled frames fallback (1 fps, 768px wide, moderate JPEG) ---
mkdir -p "$TMP/frames"
ffmpeg -y -loglevel error -i "$TMP/clip.mp4" -vf "fps=1,scale=768:-2" -q:v 5 "$TMP/frames/frame_%02d.jpg"
python3 - "$TMP" <<'PY'
import base64, glob, json, sys, os
tmp = sys.argv[1]
parts = []
for i, f in enumerate(sorted(glob.glob(tmp + "/frames/frame_*.jpg"))):
    b64 = base64.b64encode(open(f, "rb").read()).decode()
    parts.append({"type": "text", "text": f"[frame at second {i}]"})
    parts.append({"type": "image_url", "image_url": {"url": "data:image/jpeg;base64," + b64}})
json.dump(parts, open(tmp + "/frames_parts.json", "w"))
print("frames sent:", len(glob.glob(tmp + "/frames/frame_*.jpg")), "total bytes:",
      sum(os.path.getsize(f) for f in glob.glob(tmp + "/frames/frame_*.jpg")))
PY
GF_ENDPOINT="$ENDPOINT" GF_MODEL="$MODEL" ask "TEST B: sampled frames (image_url)" "$TMP/frames_parts.json" | tee "$TMP/b.txt"

echo
echo "SUMMARY"
rg -q "42" "$TMP/a.txt" && echo "A (video): ANSWERED 42 — video works" || echo "A (video): no correct answer"
rg -q "42" "$TMP/b.txt" && echo "B (frames): ANSWERED 42 — frames work" || echo "B (frames): no correct answer"
