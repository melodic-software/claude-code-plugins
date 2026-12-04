#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/pr-require-checks.yml"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=lib/ci-step.sh
. "$ROOT/scripts/lib/ci-step.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

NAME='Require factory pipeline verdict on this head'
step="$(ci_step::read "$WORKFLOW" "$NAME" "$TMP_ROOT/body.sh")" || ci_step::abort "$WORKFLOW" "$NAME"
if [[ "$step" == *"github.event_name == 'pull_request' || github.event_name == 'merge_group'"* && "$step" == *"github.event.pull_request.draft != true"* && "$step" != *"continue-on-error"* ]]; then
  ok "step runs on non-draft pull_request and merge_group and never continues on error"
else
  fail "step condition or fail-closed policy drifted"
fi

cat >"$TMP_ROOT/gh-read.sh" <<'EOF'
gh_read() {
  local endpoint="$1"
  printf '%s\n' "$*" >>"$STUB_LOG"
  case "$endpoint" in
    repos/*/pulls/*)
      [[ "${STUB_FAIL:-}" != pull ]] || return 1
      if [[ "${2:-}" == --jq ]]; then
        printf '%s\n' "${STUB_PULL_SHA:-}"
      else
        printf '{"head":{"sha":"%s"}}\n' "${STUB_PULL_SHA:-}"
      fi
      ;;
    repos/*/actions/workflows/factory-pr-pipeline.yml/runs*)
      [[ "${STUB_FAIL:-}" != runs ]] || return 1
      printf '%s\n' "$STUB_RUNS"
      ;;
    *) return 1 ;;
  esac
}
EOF

mkdir -p "$TMP_ROOT/bin"
cat >"$TMP_ROOT/bin/sleep" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "$TMP_ROOT/bin/sleep"

HEAD="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
BASE="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
REF="refs/heads/gh-readonly-queue/main/pr-42-$BASE"

run_case() {
  local label="$1" want_rc="$2" event="$3" runs_json="$4"
  local out rc
  : >"$TMP_ROOT/log"
  out="$(PATH="$TMP_ROOT/bin:$PATH" RUNNER_TEMP="$TMP_ROOT" STUB_LOG="$TMP_ROOT/log" \
    GITHUB_REPOSITORY="o/r" EVENT_NAME="$event" PR_HEAD_SHA="${CASE_HEAD-$HEAD}" \
    GITHUB_REF="${CASE_REF-$REF}" STUB_PULL_SHA="${CASE_PULL_SHA-$HEAD}" \
    STUB_FAIL="${CASE_FAIL:-}" STUB_RUNS="$runs_json" \
    bash -e "$TMP_ROOT/body.sh" 2>&1)" && rc=0 || rc=$?
  if [[ "$rc" -ne "$want_rc" ]]; then
    fail "$label: expected rc=$want_rc got rc=$rc out='$out'"
  elif [[ -n "${5:-}" && "$out" != *"$5"* ]]; then
    fail "$label: output lacks '$5': '$out'"
  else
    ok "$label"
  fi
}

GOOD_RUN='{"workflow_runs":[{"id":10,"path":".github/workflows/factory-pr-pipeline.yml","head_sha":"'"$HEAD"'","event":"pull_request","status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/10"}]}'
FAILED_RUN='{"workflow_runs":[{"id":11,"path":".github/workflows/factory-pr-pipeline.yml","head_sha":"'"$HEAD"'","event":"pull_request","status":"completed","conclusion":"failure","html_url":"https://github.com/o/r/actions/runs/11"}]}'
SPOOFED_PATH='{"workflow_runs":[{"id":12,"path":".github/workflows/evil.yml","head_sha":"'"$HEAD"'","event":"pull_request","status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/12"}]}'
WRONG_SHA='{"workflow_runs":[{"id":13,"path":".github/workflows/factory-pr-pipeline.yml","head_sha":"'"$BASE"'","event":"pull_request","status":"completed","conclusion":"success","html_url":"https://github.com/o/r/actions/runs/13"}]}'
PENDING_RUN='{"workflow_runs":[{"id":14,"path":".github/workflows/factory-pr-pipeline.yml","head_sha":"'"$HEAD"'","event":"pull_request","status":"in_progress","conclusion":null,"html_url":"https://github.com/o/r/actions/runs/14"}]}'
EMPTY_RUNS='{"workflow_runs":[]}'

run_case "pull_request passes on completed success from factory-pr-pipeline.yml" 0 pull_request "$GOOD_RUN" \
  "$HEAD: .github/workflows/factory-pr-pipeline.yml passed"
run_case "merge_group passes when queued PR head has completed success" 0 merge_group "$GOOD_RUN" \
  "$HEAD: .github/workflows/factory-pr-pipeline.yml passed"
run_case "pull_request fails closed on failure conclusion" 1 pull_request "$FAILED_RUN" \
  "completed with conclusion 'failure'"
run_case "pull_request fails closed on spoofed workflow path" 1 pull_request "$SPOOFED_PATH" \
  "no .github/workflows/factory-pr-pipeline.yml run started"
run_case "pull_request fails closed on mismatched head_sha" 1 pull_request "$WRONG_SHA" \
  "no .github/workflows/factory-pr-pipeline.yml run started"
run_case "pull_request fails closed when run stays in_progress past retry cap" 1 pull_request "$PENDING_RUN" \
  "did not complete with success"
run_case "merge_group fails closed immediately on pending run" 1 merge_group "$PENDING_RUN" \
  "did not complete with success"
run_case "pull_request fails closed when no run exists" 1 pull_request "$EMPTY_RUNS" \
  "no .github/workflows/factory-pr-pipeline.yml run started"
CASE_HEAD="not-a-sha" run_case "non-40-hex head SHA fails closed" 1 pull_request "$GOOD_RUN" \
  "is not a 40-hex commit SHA"
CASE_REF="refs/heads/main" run_case "unparseable merge_group ref fails closed" 1 merge_group "$GOOD_RUN" \
  "cannot read a pull request number"
CASE_FAIL=pull run_case "merge_group pull read failure fails closed" 1 merge_group "$GOOD_RUN" \
  "could not read #42 head SHA"
CASE_FAIL=runs run_case "workflow runs read failure fails closed" 1 pull_request "$GOOD_RUN" \
  "could not read Factory PR Pipeline workflow runs"

test_harness::report
