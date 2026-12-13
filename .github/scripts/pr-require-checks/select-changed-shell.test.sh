#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/select-changed-shell.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/select-changed-shell.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/scripts"
cat >"$TMP/repo/scripts/select-shell-lint-files.sh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$1" >"$TMP/arg.txt"
if [[ "\${FAIL_SELECT:-0}" == "1" ]]; then
  exit 1
fi
printf 'scripts/a.sh\nscripts/b.sh\n'
EOF
chmod +x "$TMP/repo/scripts/select-shell-lint-files.sh"

: >"$TMP/out"
(
  cd "$TMP/repo" || exit 1
  DIFF_BASE="abc" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT"
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/arg.txt")" == "abc" ]] && grep -qxF 'scripts/a.sh' "$TMP/out" && grep -qxF 'scripts/b.sh' "$TMP/out"; then
  ok "writes multiline SHELL_FILES output from select-shell-lint-files.sh"
else
  bad "writes multiline SHELL_FILES output from select-shell-lint-files.sh" "rc=$rc out=$(cat "$TMP/out")"
fi

: >"$TMP/out"
(
  cd "$TMP/repo" || exit 1
  FAIL_SELECT=1 DIFF_BASE="abc" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT"
)
rc=$?
if [[ "$rc" -eq 0 ]] && [[ "$(cat "$TMP/out")" == $'files<<SHELL_FILES\n\nSHELL_FILES' ]]; then
  ok "degrades to empty files list when select-shell-lint-files.sh fails"
else
  bad "degrades to empty files list when select-shell-lint-files.sh fails" "rc=$rc out=$(cat "$TMP/out")"
fi

test_harness::report
