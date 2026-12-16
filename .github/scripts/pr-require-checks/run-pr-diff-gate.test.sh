#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/run-pr-diff-gate.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/run-pr-diff-gate.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat >"$TMP/gate.sh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >"$TMP/gate-args.txt"
exit "\${GATE_RC:-0}"
EOF
chmod +x "$TMP/gate.sh"

out="$(GITHUB_EVENT_NAME="push" DIFF_BASE="" bash "$SCRIPT" --notice "changed shell files against" "$TMP/gate.sh" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 && ! -e "$TMP/gate-args.txt" &&
  "$out" == "::notice::Declined on a push event; there is no base ref to diff changed shell files against." ]]; then
  ok "empty DIFF_BASE emits custom notice and skips gate"
else
  bad "empty DIFF_BASE emits custom notice and skips gate" "rc=$rc out=$out"
fi

GITHUB_EVENT_NAME="pull_request" DIFF_BASE="origin/main" bash "$SCRIPT" "$TMP/gate.sh" --check-bump
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/gate-args.txt")" == "--check-bump origin/main" ]]; then
  ok "pull_request forwards extra flags and appends DIFF_BASE"
else
  bad "pull_request forwards extra flags and appends DIFF_BASE" "rc=$rc args=$(cat "$TMP/gate-args.txt" 2>/dev/null)"
fi

GITHUB_EVENT_NAME="merge_group" DIFF_BASE="0123456789abcdef0123456789abcdef01234567" bash "$SCRIPT" "$TMP/gate.sh" --check-bump
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/gate-args.txt")" == "--check-bump 0123456789abcdef0123456789abcdef01234567" ]]; then
  ok "merge_group forwards extra flags and appends DIFF_BASE SHA"
else
  bad "merge_group forwards extra flags and appends DIFF_BASE SHA" "rc=$rc args=$(cat "$TMP/gate-args.txt" 2>/dev/null)"
fi

GITHUB_EVENT_NAME="pull_request" DIFF_BASE="origin/main" GATE_RC=3 bash "$SCRIPT" "$TMP/gate.sh" >/dev/null 2>&1
rc=$?
if [[ "$rc" -eq 3 ]]; then
  ok "propagates failing gate exit status"
else
  bad "propagates failing gate exit status" "rc=$rc"
fi

bash "$SCRIPT" >/dev/null 2>&1
rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "missing gate command exits 2"
else
  bad "missing gate command exits 2" "rc=$rc"
fi

test_harness::report
