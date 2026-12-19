#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1

declare -A part_of=(
  [test_demo_video]=pipeline [test_edit_math]=pipeline [test_recorder]=pipeline
  [test_edit_plan]=steps [test_narration]=steps [test_recorded_motion]=steps
)
part=${1:-}
[[ $part == pipeline || $part == steps ]] || {
  echo "usage: demo-video-run.sh pipeline | steps" >&2
  exit 2
}
modules=()
for f in test_*.py; do
  m=${f%.py}
  if [[ -z ${part_of[$m]+x} ]]; then
    echo "FAIL: $f is in no part of demo-video-run.sh, so no suite runs it" >&2
    exit 1
  fi
  [[ ${part_of[$m]} == "$part" ]] && modules+=("$m")
done

if ! command -v python3 >/dev/null 2>&1; then
  echo "SKIP: python3 not found"
  exit 0
fi

missing=()
for module in numpy PIL; do
  python3 -c "import $module" 2>/dev/null || missing+=("$module")
done
command -v ffmpeg >/dev/null 2>&1 || missing+=(ffmpeg)
command -v ffprobe >/dev/null 2>&1 || missing+=(ffprobe)

if ((${#missing[@]} > 0)); then
  if [[ "${DEMO_VIDEO_REQUIRE_DEPS:-}" == 1 ]]; then
    echo "FAIL: ${missing[*]} missing and DEMO_VIDEO_REQUIRE_DEPS=1 (install ../requirements.txt with --require-hashes)" >&2
    exit 1
  fi
  echo "SKIP: demo-video $part tests: ${missing[*]} missing (set DEMO_VIDEO_REQUIRE_DEPS=1 to fail instead)" >&2
  exit 0
fi

exec python3 -m unittest "${modules[@]}" -q
