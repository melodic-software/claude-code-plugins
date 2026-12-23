#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/select-changed-shell.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/select-changed-shell.sh"

# shellcheck source=scripts/lib/test-harness.sh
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
  DIFF_BASE="abc" RUNNER_TEMP="$TMP" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT"
)
rc=$?
list="$(sed -n 's/^files-from=//p' "$TMP/out")"
if [[ "$rc" -eq 0 && "$(cat "$TMP/arg.txt")" == "abc" && -f "$list" && "$(cat "$list")" == $'scripts/a.sh\nscripts/b.sh' ]]; then
  ok "writes the selection to a file and outputs only its path"
else
  bad "writes the selection to a file and outputs only its path" "rc=$rc out=$(cat "$TMP/out")"
fi

: >"$TMP/out"
(
  cd "$TMP/repo" || exit 1
  FAIL_SELECT=1 DIFF_BASE="abc" RUNNER_TEMP="$TMP" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT"
)
rc=$?
if [[ "$rc" -eq 0 ]] && [[ "$(cat "$TMP/out")" == 'files-from=' ]]; then
  ok "outputs no list, so the whole tree is linted, when select-shell-lint-files.sh fails"
else
  bad "outputs no list, so the whole tree is linted, when select-shell-lint-files.sh fails" "rc=$rc out=$(cat "$TMP/out")"
fi

test_harness::report
