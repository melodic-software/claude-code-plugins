#!/usr/bin/env bash
# test-scope: .github/actions/check-commit-delta/* .github/workflows/pr-test-platforms.yml
set -euo pipefail
shopt -s inherit_errexit

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/actions/check-commit-delta/check.sh"
WORKFLOW="$ROOT/.github/workflows/pr-test-platforms.yml"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

cat >"$tmp/bin/gh" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >"${FAKE_GH_ARGS:?}"
if [[ -n "${FAKE_GH_OUT:-}" ]]; then
  printf '%s\n' "$FAKE_GH_OUT"
fi
if [[ "${FAKE_GH_EXIT:-0}" -ne 0 ]]; then
  echo "gh: HTTP 500" >&2
  exit "${FAKE_GH_EXIT}"
fi
SH
chmod +x "$tmp/bin/gh"

run_case() {
  local sha="$1" fake_out="$2" fake_exit="${3:-0}" wf="${4:-pr-test-platforms.yml}"
  : >"$tmp/out"
  : >"$tmp/args"
  case_rc=0
  case_stdout="$(
    PATH="$tmp/bin:$PATH" \
      FAKE_GH_ARGS="$tmp/args" \
      FAKE_GH_OUT="$fake_out" \
      FAKE_GH_EXIT="$fake_exit" \
      GITHUB_REPOSITORY="melodic-software/claude-code-plugins" \
      GITHUB_SHA="$sha" \
      GITHUB_OUTPUT="$tmp/out" \
      WORKFLOW_FILE="$wf" \
      TARGET_BRANCH="main" \
      TARGET_EVENT="schedule" \
      bash "$SCRIPT" 2>&1
  )" || case_rc=$?
  case_outputs="$(cat "$tmp/out")"
  case_args="$(cat "$tmp/args")"
}

sha_a="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
sha_b="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

run_case "$sha_a" "$sha_a" 0
if [[ "$case_rc" -eq 0 && "$case_outputs" == $'should-run=false\nlast-sha='"$sha_a" ]] &&
  [[ "$case_args" == *"repos/melodic-software/claude-code-plugins/actions/workflows/pr-test-platforms.yml/runs?branch=main&event=schedule&status=success&per_page=1"* ]]; then
  ok "unchanged HEAD sets should-run=false and queries the expected endpoint"
else
  fail "unchanged HEAD failed (rc=$case_rc, out=$case_outputs, args=$case_args)"
fi

run_case "$sha_b" "$sha_a" 0
if [[ "$case_rc" -eq 0 && "$case_outputs" == $'should-run=true\nlast-sha='"$sha_a" ]]; then
  ok "changed HEAD sets should-run=true"
else
  fail "changed HEAD failed (rc=$case_rc, out=$case_outputs)"
fi

run_case "$sha_b" "" 0
if [[ "$case_rc" -eq 0 && "$case_outputs" == $'should-run=true\nlast-sha=' ]]; then
  ok "missing prior successful run fails open with should-run=true"
else
  fail "missing prior run failed (rc=$case_rc, out=$case_outputs)"
fi

run_case "$sha_b" $'{\n  "message": "API rate limit exceeded"\n}' 1
if [[ "$case_rc" -eq 0 && "$case_outputs" == $'should-run=true\nlast-sha=' && "$case_stdout" == *"::warning::check-commit-delta: run lookup failed; running."* ]]; then
  ok "gh api error with multi-line JSON body fails open with empty last-sha"
else
  fail "gh api error failed (rc=$case_rc, out=$case_outputs, stdout=$case_stdout)"
fi

run_case "$sha_b" "not-a-sha" 0
if [[ "$case_rc" -eq 0 && "$case_outputs" == $'should-run=true\nlast-sha=' && "$case_stdout" == *"::warning::check-commit-delta: unexpected head_sha from lookup; running."* ]]; then
  ok "unexpected non-SHA response fails open with empty last-sha"
else
  fail "unexpected non-SHA response failed (rc=$case_rc, out=$case_outputs, stdout=$case_stdout)"
fi

run_case "$sha_b" "$sha_a" 0 "../escape.yml"
if [[ "$case_rc" -ne 0 && "$case_stdout" == *"invalid workflow filename"* ]]; then
  ok "invalid workflow filename fails closed"
else
  fail "invalid workflow filename was not rejected (rc=$case_rc, out=$case_stdout)"
fi

if grep -q 'uses: \$/\.github/actions/check-commit-delta' "$WORKFLOW" &&
  grep -q 'workflow: pr-test-platforms\.yml' "$WORKFLOW" &&
  grep -q "github\.event_name != 'schedule' || needs\.check-delta\.outputs\.should-run == 'true'" "$WORKFLOW" &&
  grep -Fq "!cancelled() && needs.select-tests-windows.result == 'success' && needs.select-tests-windows.outputs.run-windows == 'true'" "$WORKFLOW" &&
  grep -Fq "!cancelled() && needs.select-tests-windows.result == 'success' && github.event_name == 'pull_request' && needs.select-tests-windows.outputs.run-hook-budget-windows == 'true'" "$WORKFLOW" &&
  grep -Fq "!cancelled() && needs.select-tests-windows.result == 'success' && needs.select-tests-windows.outputs.run-macos == 'true'" "$WORKFLOW"; then
  ok "live: pr-test-platforms.yml guards scheduled runs with check-commit-delta and keeps downstream platform lanes running when check-delta is skipped"
else
  fail "live: pr-test-platforms.yml does not wire check-commit-delta and downstream guards as expected"
fi

test_harness::report
