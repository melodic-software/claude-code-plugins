#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/run-lint-full.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/run-lint-full.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/plugins/bash-format/git-hooks"
cat >"$TMP/repo/plugins/bash-format/git-hooks/lint-full.sh" <<EOF
#!/usr/bin/env sh
printf '%s\n' "\$*" >"$TMP/args.txt"
exit "\${FAIL_LINT:-0}"
EOF

out="$(
  cd "$TMP/repo" || exit 1
  DIFF_BASE="" bash "$SCRIPT" 2>&1
)"
rc=$?
if [[ "$rc" -eq 0 && ! -e "$TMP/args.txt" && "$out" == *"::notice::No lane base, so lint-full has no range to check."* ]]; then
  ok "skips with notice when DIFF_BASE is empty"
else
  bad "skips with notice when DIFF_BASE is empty" "rc=$rc out=$out"
fi

(
  cd "$TMP/repo" || exit 1
  DIFF_BASE="deadbeef" bash "$SCRIPT"
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/args.txt")" == "--base deadbeef" ]]; then
  ok "passes --base DIFF_BASE to lint-full.sh"
else
  bad "passes --base DIFF_BASE to lint-full.sh" "rc=$rc args=$(cat "$TMP/args.txt" 2>/dev/null)"
fi

(
  cd "$TMP/repo" || exit 1
  FAIL_LINT=2 DIFF_BASE="deadbeef" bash "$SCRIPT" >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "propagates lint-full.sh exit status"
else
  bad "propagates lint-full.sh exit status" "rc=$rc"
fi

test_harness::report
