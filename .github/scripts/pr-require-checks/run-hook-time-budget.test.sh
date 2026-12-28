#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/run-hook-time-budget.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/run-hook-time-budget.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/scripts"
cat >"$TMP/repo/scripts/check-git-hook-time-budget.sh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >"$TMP/args.txt"
if [[ "\${FAIL_CHECK:-0}" == "1" ]]; then
  exit 1
fi
printf 'applies=%s\n' "\${SCOPE_APPLIES:-false}"
EOF
chmod +x "$TMP/repo/scripts/check-git-hook-time-budget.sh"

(
  cd "$TMP/repo" || exit 1
  : >"$TMP/out"
  GITHUB_EVENT_NAME="pull_request" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT" --scope-only
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/args.txt")" == "--base HEAD^1 --scope-only" && "$(cat "$TMP/out")" == "applies=false" ]]; then
  ok "--scope-only on pull_request uses script output"
else
  bad "--scope-only on pull_request uses script output" "rc=$rc out=$(cat "$TMP/out")"
fi

(
  cd "$TMP/repo" || exit 1
  : >"$TMP/out"
  GITHUB_EVENT_NAME="merge_group" GITHUB_OUTPUT="$TMP/out" FAIL_CHECK=1 bash "$SCRIPT" --scope-only
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/out")" == "applies=true" ]]; then
  ok "--scope-only falls back to applies=true when scope probe fails"
else
  bad "--scope-only falls back to applies=true when scope probe fails" "rc=$rc out=$(cat "$TMP/out")"
fi

(
  cd "$TMP/repo" || exit 1
  : >"$TMP/out"
  rm -f "$TMP/args.txt"
  GITHUB_EVENT_NAME="schedule" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT" --scope-only
)
rc=$?
if [[ "$rc" -eq 0 && ! -e "$TMP/args.txt" && "$(cat "$TMP/out")" == "applies=true" ]]; then
  ok "--scope-only sets applies=true without probing on schedule"
else
  bad "--scope-only sets applies=true without probing on schedule" "rc=$rc"
fi

(
  cd "$TMP/repo" || exit 1
  : >"$TMP/out"
  rm -f "$TMP/args.txt"
  GITHUB_EVENT_NAME="pull_request" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT" --scope-only --schedule-only
)
rc=$?
if [[ "$rc" -eq 0 && ! -e "$TMP/args.txt" && "$(cat "$TMP/out")" == "applies=false" ]]; then
  ok "--scope-only --schedule-only sets applies=false on pull_request without probing"
else
  bad "--scope-only --schedule-only sets applies=false on pull_request without probing" "rc=$rc out=$(cat "$TMP/out")"
fi

(
  cd "$TMP/repo" || exit 1
  : >"$TMP/out"
  rm -f "$TMP/args.txt"
  GITHUB_EVENT_NAME="schedule" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT" --scope-only --schedule-only
)
rc=$?
if [[ "$rc" -eq 0 && ! -e "$TMP/args.txt" && "$(cat "$TMP/out")" == "applies=true" ]]; then
  ok "--scope-only --schedule-only sets applies=true on schedule"
else
  bad "--scope-only --schedule-only sets applies=true on schedule" "rc=$rc out=$(cat "$TMP/out")"
fi

(
  cd "$TMP/repo" || exit 1
  RUNNER_OS="Linux" GITHUB_EVENT_NAME="pull_request" bash "$SCRIPT" >/dev/null
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/args.txt")" == "--base HEAD^1" ]]; then
  ok "full check falls back to --base HEAD^1 when DIFF_BASE is unset on Linux"
else
  bad "full check falls back to --base HEAD^1 when DIFF_BASE is unset on Linux" "rc=$rc args=$(cat "$TMP/args.txt")"
fi

(
  cd "$TMP/repo" || exit 1
  RUNNER_OS="Linux" GITHUB_EVENT_NAME="merge_group" DIFF_BASE="0123456789abcdef0123456789abcdef01234567" bash "$SCRIPT" >/dev/null
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/args.txt")" == "--base 0123456789abcdef0123456789abcdef01234567" ]]; then
  ok "full check prefers DIFF_BASE over HEAD^1 when provided on Linux"
else
  bad "full check prefers DIFF_BASE over HEAD^1 when provided on Linux" "rc=$rc args=$(cat "$TMP/args.txt")"
fi

(
  cd "$TMP/repo" || exit 1
  RUNNER_OS="Linux" GITHUB_EVENT_NAME="push" bash "$SCRIPT" >/dev/null
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/args.txt")" == "--force" ]]; then
  ok "full check passes --force outside pull_request and merge_group on Linux"
else
  bad "full check passes --force outside pull_request and merge_group on Linux" "rc=$rc args=$(cat "$TMP/args.txt")"
fi

(
  cd "$TMP/repo" || exit 1
  RUNNER_OS="Windows" GITHUB_EVENT_NAME="pull_request" bash "$SCRIPT" >/dev/null
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/args.txt")" == "--base HEAD^1 --pre-commit-mode report" ]]; then
  ok "full check passes --pre-commit-mode report on Windows pull_request"
else
  bad "full check passes --pre-commit-mode report on Windows pull_request" "rc=$rc args=$(cat "$TMP/args.txt")"
fi

(
  cd "$TMP/repo" || exit 1
  RUNNER_OS="Windows" GITHUB_EVENT_NAME="push" bash "$SCRIPT" >/dev/null
)
rc=$?
if [[ "$rc" -eq 0 && "$(cat "$TMP/args.txt")" == "--force --pre-commit-mode report" ]]; then
  ok "full check passes --force --pre-commit-mode report on Windows push"
else
  bad "full check passes --force --pre-commit-mode report on Windows push" "rc=$rc args=$(cat "$TMP/args.txt")"
fi

(
  cd "$TMP/repo" || exit 1
  GITHUB_EVENT_NAME="pull_request" FAIL_CHECK=1 bash "$SCRIPT" >/dev/null 2>&1
)
rc=$?
if [[ "$rc" -eq 0 ]]; then
  bad "full check propagates failure" "rc=$rc"
else
  ok "full check propagates failure"
fi

rm -f "$TMP/args.txt"
out="$(
  cd "$TMP/repo" || exit 1
  GITHUB_EVENT_NAME="pull_request" bash "$SCRIPT" --bogus 2>&1
)"
rc=$?
if [[ "$rc" -eq 2 && "$out" == *"::error::run-hook-time-budget.sh: unknown option --bogus"* && ! -e "$TMP/args.txt" ]]; then
  ok "rejects unknown option with exit 2 without running stub"
else
  bad "rejects unknown option with exit 2 without running stub" "rc=$rc out=$out"
fi

test_harness::report
