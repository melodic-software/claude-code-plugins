#!/usr/bin/env bash
set -euo pipefail

PACKAGE="${PACKAGE:-}"
NATIVE_DIR="${NATIVE_DIR:-}"
RUNNER_TEMP="${RUNNER_TEMP:-}"

binary="$PACKAGE/bin/claude.exe"
# portability-ok: runs on ubuntu-24.04 runner
if [[ ! -f "$binary" || -L "$binary" ]] || [[ "$(stat -c %s "$binary")" -le 20000000 ]]; then
  echo "::error::No native Claude Code binary over 20 MB at $binary. Use the host changelog apply Phase 5 procedure."
  exit 1
fi
mkdir -p "$NATIVE_DIR"
harness=plugins/harness-ops/skills
inventory="$harness/inventory/scripts/inventory.py"
store=docs/native-surfaces/records.json
drift="$harness/changelog/scripts/native_drift.py"
check=0
check_out="$(python3 "$inventory" --binary "$binary" --self-check 2>&1)" || check=$?
printf '%s\n' "$check_out"
if [[ "$check" == 1 && "$check_out" == *"Bun AOT format (BUNAOT01)"* ]]; then
  echo "::warning::Native binary uses Bun AOT format (BUNAOT01) with no embedded JS source bundle; skipping native-surface baseline extraction."
  printf '{"skipped":true,"reason":"bun-aot"}\n' >"$NATIVE_DIR/skipped.json"
  exit 0
fi
if [[ "$check" != 0 && "$check" != 3 ]]; then
  echo "::error::Native inventory self-check failed ($check). See the host changelog apply Phase 5 procedure."
  exit 1
fi
python3 "$inventory" --binary "$binary" --binary-only --docs --out "$RUNNER_TEMP/native-inventory.json"
detect=0
python3 "$harness/audit-native-overlap/scripts/overlap.py" detect \
  --inventory "$RUNNER_TEMP/native-inventory.json" --store "$store" --out "$RUNNER_TEMP/native-detect.json" || detect=$?
[[ "$detect" == 0 || "$detect" == 3 ]]
python3 "$drift" summarize --inventory "$RUNNER_TEMP/native-inventory.json" \
  --detect "$RUNNER_TEMP/native-detect.json" --out "$NATIVE_DIR/summary.json"
python3 "$drift" diff --current "$NATIVE_DIR/summary.json" \
  --previous docs/upstream/claude-code-native-surfaces.min.json --store "$store" \
  --detect "$RUNNER_TEMP/native-detect.json" --self-check-exit "$check" --out "$NATIVE_DIR/diff.json"
