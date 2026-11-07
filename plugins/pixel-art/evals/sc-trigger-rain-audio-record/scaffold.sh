#!/usr/bin/env bash
# An empty workspace holding audio/rain.wav, a short mono noise loop the scene embeds.
set -euo pipefail
mkdir -p audio
python3 - <<'EOF'
import random
import wave

random.seed(7)
rate = 8000
with wave.open("audio/rain.wav", "wb") as out:
    out.setnchannels(1)
    out.setsampwidth(1)
    out.setframerate(rate)
    out.writeframes(bytes(128 + random.randint(-20, 20) for _ in range(rate // 2)))
EOF
