#!/usr/bin/env bash
# test-scope: .github/scripts/upstream-apply-changelog/check-native-surfaces.sh .github/workflows/_upstream-apply-changelog-native.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/upstream-apply-changelog/check-native-surfaces.sh"
WORKFLOW="$ROOT/.github/workflows/_upstream-apply-changelog-native.yml"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

if grep -qF 'run: bash .github/scripts/upstream-apply-changelog/check-native-surfaces.sh' "$WORKFLOW"; then
  ok "workflow invokes check-native-surfaces.sh"
else
  fail "workflow does not invoke check-native-surfaces.sh"
fi

out="$(PACKAGE="$TMP_ROOT/pkg" NATIVE_DIR="$TMP_ROOT/native" RUNNER_TEMP="$TMP_ROOT/runner" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::No native Claude Code binary over 20 MB"* ]]; then
  ok "fails closed when native binary is missing"
else
  fail "missing binary: rc=$rc out='$out'"
fi

WORK="$TMP_ROOT/work"
BIN="$TMP_ROOT/bin"
PKG="$TMP_ROOT/pkg"
NATIVE="$TMP_ROOT/native"
RUNNER="$TMP_ROOT/runner"
mkdir -p "$WORK" "$BIN" "$PKG/bin" "$RUNNER"
truncate -s 20000001 "$PKG/bin/claude.exe"

cat >"$BIN/python3" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$PY_LOG"
out=""
while [ $# -gt 0 ]; do
  if [ "$1" = --out ]; then out=$2; shift; fi
  shift
done
if [ -n "$out" ]; then
  printf '{}\n' >"$out"
fi
exit 0
SH
chmod +x "$BIN/python3"

py_log="$TMP_ROOT/py.log"
: >"$py_log"
out="$(cd "$WORK" && PATH="$BIN:$PATH" PY_LOG="$py_log" PACKAGE="$PKG" NATIVE_DIR="$NATIVE" \
  RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && -f "$NATIVE/summary.json" && -f "$NATIVE/diff.json" ]] &&
  grep -q -- '--self-check' "$py_log" && grep -q -- 'overlap.py detect' "$py_log"; then
  ok "runs inventory self-check, overlap detection, summarize, and diff for valid binary"
else
  fail "valid binary flow failed: rc=$rc out='$out' log='$(cat "$py_log")'"
fi

NATIVE_AOT="$TMP_ROOT/native-aot"
cat >"$BIN/python3" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$PY_LOG"
echo "BROKEN: binary uses Bun AOT format (BUNAOT01) with no embedded JS source bundle"
exit 1
SH
chmod +x "$BIN/python3"

: >"$py_log"
out="$(cd "$WORK" && PATH="$BIN:$PATH" PY_LOG="$py_log" PACKAGE="$PKG" NATIVE_DIR="$NATIVE_AOT" \
  RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && -f "$NATIVE_AOT/skipped.json" && ! -f "$NATIVE_AOT/summary.json" ]] &&
  [[ "$out" == *"::warning::Native binary uses Bun AOT format (BUNAOT01)"* ]] &&
  ! grep -q -- 'overlap.py detect' "$py_log"; then
  ok "skips extraction cleanly with warning on Bun AOT (BUNAOT01) binary"
else
  fail "bun-aot binary flow failed: rc=$rc out='$out' log='$(cat "$py_log")'"
fi

test_harness::report
