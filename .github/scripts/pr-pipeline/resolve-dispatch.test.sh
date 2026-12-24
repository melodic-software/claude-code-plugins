#!/usr/bin/env bash
# test-scope: .github/scripts/pr-pipeline/resolve-merge.sh .github/scripts/pr-pipeline/lib-verdict.sh .github/scripts/pr-pipeline/resolve-dispatch.test.sh .github/scripts/pr-pipeline/fixtures/*.json .github/scripts/pr-pipeline/fixtures/*.jsonl docs/conventions/pr-pipeline.yaml .github/scripts/lib/fixtures/trusted-actors.json
set -uo pipefail
unset RUNNER_TEMP GITHUB_RUN_ID GITHUB_WORKFLOW_REF

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
FIX_DIR="$SELF_DIR/fixtures"
# shellcheck source=/dev/null
. "$REPO_ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/resolve-dispatch-pr-pipeline.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT
RESOLVE_STDERR="$TMP_ROOT/resolve-stderr.txt"

mkdir -p "$TMP_ROOT/bin"
cat <<'EOF' >"$TMP_ROOT/bin/gh"
#!/usr/bin/env bash
set -euo pipefail
shift
[[ "${1:-}" != "-i" ]] || shift
method="GET"
endpoint=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -X | --method) method="$2"; shift 2 ;;
    --jq | --arg | --argjson) shift 2 ;;
    --paginate) shift ;;
    -*) shift ;;
    *) endpoint="$1"; break ;;
  esac
done
case "$endpoint" in
  repos/*/commits/*/pulls*) cat "$MOCK_COMMIT_PULLS_FILE" ;;
  repos/*/pulls/*/files*) cat "$MOCK_PR_FILES_FILE" ;;
  repos/*/pulls/*) cat "$MOCK_PR_FILE" ;;
  repos/*/actions/runs/*/rerun-failed-jobs)
    printf '%s %s\n' "$method" "$endpoint" >>"${MOCK_RERUN_LOG:-/dev/null}"
    [[ -z "${MOCK_RERUN_FAIL:-}" ]] || exit 1
    echo '{}'
    ;;
  repos/*/actions/runs/*/attempts/*/jobs*)
    if [[ -n "${MOCK_PRC_JOBS_FILE:-}" && "$endpoint" == *"/runs/${MOCK_PRC_RUN_ID:-none}/"* ]]; then
      cat "$MOCK_PRC_JOBS_FILE"
    else
      cat "$MOCK_JOBS_FILE"
    fi
    ;;
  repos/*/actions/runs/*/jobs*) cat "$MOCK_JOBS_FILE" ;;
  repos/*/actions/runs/*/artifacts*) cat "$MOCK_ARTIFACTS_FILE" ;;
  repos/*/actions/artifacts/*/zip)
    if [[ -n "${MOCK_CTX_ARTIFACT_ID:-}" && "$endpoint" == *"/artifacts/${MOCK_CTX_ARTIFACT_ID}/zip" ]]; then
      [[ -n "${MOCK_CTX_ARTIFACT_ZIP_FILE:-}" ]] || exit 1
      cat "$MOCK_CTX_ARTIFACT_ZIP_FILE"
    elif [[ "$endpoint" == */artifacts/17641056514/zip ]]; then
      cat "$MOCK_REVIEW_FILE_ZIP"
    else
      cat "$MOCK_ARTIFACT_ZIP_FILE"
    fi
    ;;
  repos/*/actions/runs/*) cat "$MOCK_RUN_FILE" ;;
  repos/*/actions/workflows/on-pull-request-review.yml/runs*) cat "$MOCK_REVIEW_RUNS_FILE" ;;
  repos/*/actions/workflows/pr-require-checks.yml/runs*)
    if [[ -n "${MOCK_PRC_RUNS_FILE:-}" ]]; then
      cat "$MOCK_PRC_RUNS_FILE"
    else
      echo '{"workflow_runs":[]}'
    fi
    ;;
  repos/*/check-suites/*/check-runs*)
    if [[ "$endpoint" == *"check_name=Verify%20Trigger"* ]]; then
      cat "${MOCK_VERIFY_CHECKS_FILE:-/dev/null}"
    else
      cat "$MOCK_CHECKS_FILE"
    fi
    ;;
  *) echo "unexpected gh api endpoint: $endpoint" >&2; exit 2 ;;
esac
EOF
chmod +x "$TMP_ROOT/bin/gh"

write_json() {
  local name="$1"
  cat >"$TMP_ROOT/$name"
  printf '%s\n' "$TMP_ROOT/$name"
}

make_zip() {
  local src="$1" dst="$TMP_ROOT/$2" member="${3:-telemetry.jsonl}"
  python3 -c '
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as zf:
    zf.write(sys.argv[2], sys.argv[3])
' "$dst" "$src" "$member"
  printf '%s\n' "$dst"
}

run_resolve_merge() {
  local out="$TMP_ROOT/out.txt"
  : >"$out"
  PATH="$TMP_ROOT/bin:$PATH" GITHUB_REPOSITORY="$REPO" GITHUB_OUTPUT="$out" TRUSTED_ACTORS_FILE="$TRUSTED_ACTORS_FIXTURE" PIPELINE_CONFIG_FILE="$PIPELINE_CFG" "$@" bash "$SELF_DIR/resolve-merge.sh" >/dev/null 2>"$RESOLVE_STDERR"
  cat "$RESOLVE_STDERR" >&2
  cat "$out"
}

assert_has() {
  local hay="$1" needle="$2" msg="$3"
  if grep -qxF "$needle" <<<"$hay"; then
    ok "$msg"
  else
    fail "$msg (expected '$needle', got: $hay)"
  fi
}

assert_only() {
  local got="$1" want="$2" msg="$3"
  if [[ "$got" == "$want" ]]; then
    ok "$msg"
  else
    fail "$msg (expected only '$want', got: $got)"
  fi
}

REPO="melodic-software/claude-code-plugins"
TRUSTED_ACTORS_FIXTURE="$REPO_ROOT/.github/scripts/lib/fixtures/trusted-actors.json"
PIPELINE_CFG="$REPO_ROOT/docs/conventions/pr-pipeline.yaml"

CTX_CAPTURED="$FIX_DIR/partition-summary-50649600551.json"
PR_NUM="$(jq -r '.pr_number' "$CTX_CAPTURED")"
SHA="$(jq -r '.head_sha' "$CTX_CAPTURED")"
OLD_SHA="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
MAIN_TIP_SHA="cccccccccccccccccccccccccccccccccccccccc"
RUN_ID="$(jq -r '.id' "$FIX_DIR/workflow-run-47405314875.json")"
CTX_ARTIFACT_ID="15880226230"
PRC_RUN_ID="99112233"

COMMIT_PULLS_EMPTY="$(write_json commit-pulls-empty.json <<<'[]')"
PR_DISPATCH="$(jq --argjson pr "$PR_NUM" --arg sha "$SHA" '.number = $pr | .head.sha = $sha' "$FIX_DIR/pr-21065.json" | write_json pr-dispatch.json)"

DISPATCH_RUN_MAIN="$(jq --arg sha "$MAIN_TIP_SHA" '
  .conclusion = "success"
  | .event = "workflow_dispatch"
  | .head_branch = "main"
  | .head_sha = $sha
  | .pull_requests = []
  | .referenced_workflows = [
      {"path":"melodic-software/ci-workflows/.github/workflows/verify-trigger.yml@main","ref":"refs/heads/main"},
      {"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}
    ]
' "$FIX_DIR/workflow-run-47405314875.json" | write_json dispatch-run-main.json)"
DISPATCH_RUN_ATTEMPT2="$(jq '.run_attempt = 2' "$DISPATCH_RUN_MAIN" | write_json dispatch-run-attempt2.json)"
DISPATCH_RUN_NON_MAIN="$(jq '.head_branch = "feat/other"' "$DISPATCH_RUN_MAIN" | write_json dispatch-run-non-main.json)"
DISPATCH_RUN_SPOOF_WF="$(jq '.referenced_workflows = [{"path":"melodic-software/ci-workflows/.github/workflows/verify-trigger.yml@main","ref":"refs/heads/main"},{"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@feat","ref":"refs/heads/feat"}]' "$DISPATCH_RUN_MAIN" | write_json dispatch-run-spoof-wf.json)"
DISPATCH_RUN_NO_VERIFY_WF="$(jq '.referenced_workflows = [{"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}]' "$DISPATCH_RUN_MAIN" | write_json dispatch-run-no-verify-wf.json)"
DISPATCH_RUN_UNTRUSTED_ACTOR="$(jq '.actor = {"login":"intruder","id":9999001,"type":"User"} | .triggering_actor = {"login":"intruder","id":9999001,"type":"User"}' "$DISPATCH_RUN_MAIN" | write_json dispatch-run-untrusted-actor.json)"
DISPATCH_RUN_BOT_ACTOR="$(jq '.actor = {"login":"melodic-automation-lanes[bot]","id":337595936,"type":"Bot"} | .triggering_actor = {"login":"melodic-automation-lanes[bot]","id":337595936,"type":"Bot"}' "$DISPATCH_RUN_MAIN" | write_json dispatch-run-bot-actor.json)"

JOBS_PASS="$FIX_DIR/jobs-47405314875.json"
CHECKS_PASS="$FIX_DIR/check-runs-128195815879-verdict.json"
VERIFY_CHECKS_PASS="$(write_json verify-checks-pass.json <<<'{"total_count":1,"check_runs":[{"id":910,"name":"Verify Trigger / Verify Trigger","app":{"slug":"github-actions"},"status":"completed","conclusion":"success"}]}')"
VERIFY_CHECKS_FAIL="$(jq '.check_runs[0].conclusion = "failure"' "$VERIFY_CHECKS_PASS" | write_json verify-checks-fail.json)"

ARTIFACTS_DISPATCH="$(jq --argjson cid "$CTX_ARTIFACT_ID" --arg pr "$PR_NUM" --arg run "$RUN_ID" '
  (.artifacts[] | select(.id == $cid) | .name) = "automation-pr-context-\($pr)-1"
  | (.artifacts[] | select(.name == "automation-otel-review-21065-47405314875-1") | .name) = "automation-otel-review-\($pr)-\($run)-1"
' "$FIX_DIR/artifacts-47405314875.json" | write_json artifacts-dispatch.json)"
ARTIFACTS_DISPATCH_ATT2="$(jq --argjson cid "$CTX_ARTIFACT_ID" --arg pr "$PR_NUM" --arg run "$RUN_ID" '
  (.artifacts[] | select(.id == $cid) | .name) = "automation-pr-context-\($pr)-2"
  | (.artifacts[] | select(.name == "automation-otel-review-\($pr)-\($run)-1") | .name) = "automation-otel-review-\($pr)-\($run)-2"
' "$ARTIFACTS_DISPATCH" | write_json artifacts-dispatch-att2.json)"
ARTIFACTS_NONE="$(jq '.total_count = 0 | .artifacts = []' "$ARTIFACTS_DISPATCH" | write_json artifacts-none.json)"
ARTIFACTS_DISPATCH_AMBIGUOUS="$(jq --arg pr "$PR_NUM" --arg run "$RUN_ID" '
  .artifacts += [(.artifacts[] | select(.name == "automation-otel-review-\($pr)-\($run)-1") | .id = 15879452999 | .name = "automation-otel-review-99999-\($run)-1")]
' "$ARTIFACTS_DISPATCH" | write_json artifacts-dispatch-ambiguous.json)"
ARTIFACTS_DISPATCH_WRONG_RUN="$(jq --arg pr "$PR_NUM" --arg run "$RUN_ID" '
  (.artifacts[] | select(.name == "automation-otel-review-\($pr)-\($run)-1") | .workflow_run.id) = 99999999999
' "$ARTIFACTS_DISPATCH" | write_json artifacts-dispatch-wrong-run.json)"
ARTIFACTS_DISPATCH_OTHER_CTX="$(jq --arg pr "$PR_NUM" '
  .artifacts += [(.artifacts[] | select(.name == "automation-pr-context-\($pr)-1") | .id = 15880226999 | .name = "automation-pr-context-99999-1")]
' "$ARTIFACTS_DISPATCH" | write_json artifacts-dispatch-other-ctx.json)"
ARTIFACTS_DISPATCH_EXPIRED_CTX="$(jq --arg pr "$PR_NUM" '
  (.artifacts[] | select(.name == "automation-pr-context-\($pr)-1") | .expired) = true
' "$ARTIFACTS_DISPATCH" | write_json artifacts-dispatch-expired-ctx.json)"
ARTIFACTS_DISPATCH_NO_CTX="$(jq --arg pr "$PR_NUM" '
  .artifacts |= map(select(.name != "automation-pr-context-\($pr)-1"))
' "$ARTIFACTS_DISPATCH" | write_json artifacts-dispatch-no-ctx.json)"

TELEMETRY_PASS="$(jq -c --arg run "$RUN_ID" --arg pr "$PR_NUM" --arg repo_url "https://github.com/$REPO" '
  if .schemaVersion == 1 then
    .runRef.id = $run
    | .runRef.url = "\($repo_url)/actions/runs/\($run)"
    | .dispatchMetadata.runId = $run
    | .workItemRef.id = $pr
    | .workItemRef.url = "\($repo_url)/pull/\($pr)"
    | .dispatchMetadata.entityId = $pr
  elif .resourceSpans then
    (.resourceSpans[0].scopeSpans[0].spans[0].attributes[] | select(.key == "cicd.pipeline.run.id") | .value.stringValue) = $run
  else . end' "$FIX_DIR/telemetry-49929971609.jsonl" | write_json telemetry-pass.jsonl)"
TELEMETRY_ATTEMPT2="$(jq -c 'if .schemaVersion == 1 then .runRef.attempt = 2 | .dispatchMetadata.runAttempt = 2 else . end' "$TELEMETRY_PASS" | write_json telemetry-attempt2.jsonl)"
TELEMETRY_OTHER_BASE="$(jq -c 'if .schemaVersion == 1 then .dispatchMetadata.baseRef = "feat/parent" else . end' "$TELEMETRY_PASS" | write_json telemetry-other-base.jsonl)"
ZIP_PASS="$(make_zip "$TELEMETRY_PASS" telemetry-pass.zip)"
ZIP_ATTEMPT2="$(make_zip "$TELEMETRY_ATTEMPT2" telemetry-attempt2.zip)"
ZIP_OTHER_BASE="$(make_zip "$TELEMETRY_OTHER_BASE" telemetry-other-base.zip)"

CTX_STALE="$(jq --arg sha "$OLD_SHA" '.head_sha = $sha' "$CTX_CAPTURED" | write_json ctx-stale.json)"
CTX_WRONG_PR="$(jq '.pr_number = 99999' "$CTX_CAPTURED" | write_json ctx-wrong-pr.json)"
CTX_MALFORMED="$(head -c 20 "$CTX_CAPTURED" | write_json ctx-malformed.json)"
ZIP_CTX_VALID="$(make_zip "$CTX_CAPTURED" ctx-valid.zip partition-summary.json)"
ZIP_CTX_STALE="$(make_zip "$CTX_STALE" ctx-stale.zip partition-summary.json)"
ZIP_CTX_WRONG_PR="$(make_zip "$CTX_WRONG_PR" ctx-wrong-pr.zip partition-summary.json)"
ZIP_CTX_MALFORMED="$(make_zip "$CTX_MALFORMED" ctx-malformed.zip partition-summary.json)"

PRC_RUNS_FAILED_ATT1="$(jq --argjson id "$PRC_RUN_ID" --arg sha "$SHA" --argjson pr "$PR_NUM" '
  .workflow_runs[0] |= (.id = $id | .name = "PR Require Checks" | .path = ".github/workflows/pr-require-checks.yml" | .event = "pull_request" | .head_sha = $sha | .pull_requests = [{"number": $pr}] | .status = "completed" | .conclusion = "failure" | .run_attempt = 1)
' "$FIX_DIR/workflow-runs-21065.json" | write_json prc-runs-fail-1.json)"
PRC_JOBS_ONLY_CI="$(jq '.jobs[0].name = "Test Node" | .jobs[0].conclusion = "success" | .jobs[1].name = "CI Status" | .jobs[1].conclusion = "failure"' \
  "$FIX_DIR/jobs-47405314875.json" | write_json prc-jobs-only-ci.json)"

RERUN_LOG="$TMP_ROOT/reruns.log"
: >"$RERUN_LOG"
res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_VALID" MOCK_PRC_RUNS_FILE="$PRC_RUNS_FAILED_ATT1" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge proceeds for verified workflow_dispatch review run on main"
assert_has "$res" "pr-number=$PR_NUM" "merge emits PR number extracted from workflow_dispatch review artifact"
assert_has "$res" "head-sha=$SHA" "merge emits PR live head SHA for workflow_dispatch review run"
assert_has "$res" "base-ref=main" "merge emits base-ref for workflow_dispatch review run"
assert_has "$res" "pipeline-outcome=pass" "merge resolves pass for verified workflow_dispatch review run on main"
assert_has "$res" "verify-hold=false" "merge clears verify-hold for verified workflow_dispatch review run on main"
if grep -qF "POST repos/$REPO/actions/runs/$PRC_RUN_ID/rerun-failed-jobs" "$RERUN_LOG"; then
  ok "merge triggers rerun-failed-jobs on failed CI Status after passing workflow_dispatch review on main"
else
  fail "expected rerun-failed-jobs after passing workflow_dispatch review on main, got: $(cat "$RERUN_LOG")"
fi

: >"$RERUN_LOG"
res="$(run_resolve_merge env TRUSTED_ACTORS_FILE="" MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_VALID" MOCK_PRC_RUNS_FILE="$PRC_RUNS_FAILED_ATT1" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge proceeds for workflow_dispatch review on main when TRUSTED_ACTORS_FILE is unset (Verify Trigger verified)"
assert_has "$res" "pipeline-outcome=pass" "merge resolves pass when TRUSTED_ACTORS_FILE is unset"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_ATTEMPT2" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH_ATT2" MOCK_ARTIFACT_ZIP_FILE="$ZIP_ATTEMPT2" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_VALID" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge preserves run_attempt=2 for workflow_dispatch review run on main"
assert_has "$res" "pipeline-outcome=pass" "merge resolves pass on attempt 2 of workflow_dispatch review run on main"

: >"$RERUN_LOG"
res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_STALE" MOCK_PRC_RUNS_FILE="$PRC_RUNS_FAILED_ATT1" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run whose recorded reviewed head_sha is stale"
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "merge does not trigger rerun-failed-jobs when workflow_dispatch reviewed head_sha is stale"
else
  fail "unexpected rerun-failed-jobs on stale workflow_dispatch review: $(cat "$RERUN_LOG")"
fi

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_WRONG_PR" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when context artifact records wrong pr_number"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH_NO_CTX" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when context artifact is missing"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH_EXPIRED_CTX" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when context artifact is expired"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_MALFORMED" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when context partition-summary.json is malformed"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_NON_MAIN" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run on non-main branch"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_ARTIFACTS_FILE="$ARTIFACTS_NONE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when automation-otel-review artifact is missing"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH_AMBIGUOUS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when multiple PR automation-otel-review artifacts match"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH_WRONG_RUN" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when artifact workflow_run.id mismatches"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH_OTHER_CTX" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run holding another PR context artifact"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_SPOOF_WF" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run with untrusted review-pull-request referenced_workflows"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_NO_VERIFY_WF" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run missing verify-trigger referenced_workflows"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_FAIL" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_VALID" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when Verify Trigger check run failed"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_UNTRUSTED_ACTOR" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run triggered by untrusted actor"

res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_BOT_ACTOR" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run triggered by bot actor"

res="$(run_resolve_merge env TRUSTED_ACTORS_FILE="$TMP_ROOT/missing-trusted-actors.json" MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when configured TRUSTED_ACTORS_FILE is unreadable"

STD_MOCK_DIR="$TMP_ROOT/standards-mock"
mkdir -p "$STD_MOCK_DIR/components/dependabot-policy" "$STD_MOCK_DIR/components/trusted-actors"
printf '{}\n' >"$STD_MOCK_DIR/components/dependabot-policy/policy.json"
cp "$TRUSTED_ACTORS_FIXTURE" "$STD_MOCK_DIR/components/trusted-actors/trusted-actors.json"
res="$(run_resolve_merge env TRUSTED_ACTORS_FILE="" STANDARDS_POLICY_FILE="$STD_MOCK_DIR/components/dependabot-policy/policy.json" MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_UNTRUSTED_ACTOR" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge rejects untrusted workflow_dispatch actor via STANDARDS_POLICY_FILE sibling trusted-actors.json"

: >"$RERUN_LOG"
res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_OTHER_BASE" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_VALID" MOCK_PRC_RUNS_FILE="$PRC_RUNS_FAILED_ATT1" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge holds workflow_dispatch review run when telemetry baseRef mismatches PR base branch"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true when workflow_dispatch telemetry baseRef mismatches"
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "merge does not trigger rerun-failed-jobs when workflow_dispatch telemetry baseRef mismatches"
else
  fail "unexpected rerun-failed-jobs when workflow_dispatch baseRef mismatches: $(cat "$RERUN_LOG")"
fi

DEPENDABOT_RUN="$(jq --arg sha "$SHA" '
  .event = "workflow_run"
  | .display_title = "Dependabot review \($sha)"
  | .actor = {"login":"dependabot[bot]","id":49699333,"type":"Bot"}
  | .triggering_actor = .actor
' "$DISPATCH_RUN_MAIN" | write_json dependabot-run.json)"
DEPENDABOT_RUN_OTHER_ACTOR="$(jq '.actor.id = 337595936' "$DEPENDABOT_RUN" | write_json dependabot-run-other-actor.json)"
DEPENDABOT_RUN_OTHER_BRANCH="$(jq '.head_branch = "dependabot/npm_and_yarn/a"' "$DEPENDABOT_RUN" | write_json dependabot-run-other-branch.json)"
for case in "proceed=true:$DEPENDABOT_RUN:$ZIP_CTX_VALID:counts without a Verify Trigger check" \
  "proceed=false:$DEPENDABOT_RUN:$ZIP_CTX_STALE:of an older commit does not count" \
  "proceed=false:$DEPENDABOT_RUN_OTHER_ACTOR:$ZIP_CTX_VALID:by another bot does not count" \
  "proceed=false:$DEPENDABOT_RUN_OTHER_BRANCH:$ZIP_CTX_VALID:outside main does not count"; do
  IFS=: read -r want run_file ctx_zip label <<<"$case"
  res="$(run_resolve_merge env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DISPATCH" MOCK_RUN_FILE="$run_file" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_FAIL" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ctx_zip" \
    EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
  assert_has "$res" "$want" "a review started by a Dependabot push $label"
done

PR_DEPENDABOT="$(jq '.user.login = "dependabot[bot]" | .user.id = 49699333' "$PR_DISPATCH" | write_json pr-dependabot.json)"
FILES_PROTECTED="$(write_json files-protected.json <<<'[{"filename":".github/requirements-relock.txt"}]')"
ARTIFACTS_DEPENDABOT="$(jq --argjson run "$RUN_ID" --arg pr "$PR_NUM" '.artifacts += [{"id":17641056514,"name":"automation-review-state-\($pr)-\($run)-1","expired":false,"workflow_run":{"id":$run}}]' "$ARTIFACTS_DISPATCH" | write_json artifacts-dependabot.json)"
for case in "pass:pass:primary:passes when a reviewer passed both reviews" \
  "hold:skip:degraded-deterministic:holds after a stop at a usage limit" \
  "hold:skip:automation-off-deterministic:holds while both reviews are switched off"; do
  IFS=: read -r want verdict provenance label <<<"$case"
  review_file="$(jq --argjson pr "$PR_NUM" --argjson run "$RUN_ID" --arg sha "$SHA" --arg verdict "$verdict" --arg provenance "$provenance" '
    .pr_number = $pr | .run_id = $run | .head_sha = $sha
    | (.code_review, .security_review) |= (.verdict = $verdict | .provenance = (if $verdict == "pass" then "" else $provenance end) | .partitions[0] |= (.verdict = $verdict | .provenance = $provenance))
  ' "$FIX_DIR/review-state-51280422056.json" | write_json "review-file-$provenance.json")"
  res="$(run_resolve_merge env PR_REVIEW_DISABLED=true SECURITY_REVIEW_DISABLED=true MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_DEPENDABOT" MOCK_PR_FILES_FILE="$FILES_PROTECTED" MOCK_RUN_FILE="$DEPENDABOT_RUN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DEPENDABOT" MOCK_REVIEW_FILE_ZIP="$(make_zip "$review_file" "review-$provenance.zip" review-state.json)" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_VALID" \
    EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
  assert_has "$res" "pipeline-outcome=$want" "an update that needs a review, whose review a Dependabot push started, $label"
done
PRC_RUN_FAILED="$(jq '.workflow_runs[0]' "$PRC_RUNS_FAILED_ATT1" | write_json prc-run-failed.json)"
for case in "1:$DEPENDABOT_RUN:$SHA:counts" \
  "0:$DEPENDABOT_RUN:$OLD_SHA:of an older commit does not count" \
  "0:$DEPENDABOT_RUN_OTHER_ACTOR:$SHA:by another bot does not count"; do
  IFS=: read -r reruns run_file title_sha label <<<"$case"
  review_runs="$(jq --arg title "Dependabot review $title_sha" '{workflow_runs: [.display_title = $title]}' "$run_file" | write_json review-runs.json)"
  : >"$RERUN_LOG"
  res="$(run_resolve_merge env MOCK_PR_FILE="$PR_DEPENDABOT" MOCK_RUN_FILE="$PRC_RUN_FAILED" MOCK_REVIEW_RUNS_FILE="$review_runs" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
    EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER="$PR_NUM" WR_CONCLUSION=failure)"
  assert_only "$(grep -c rerun-failed-jobs "$RERUN_LOG")" "$reruns" "after CI Status failed first, a review started by a Dependabot push $label"
done

test_harness::report
