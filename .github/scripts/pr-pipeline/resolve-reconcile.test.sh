#!/usr/bin/env bash
# test-scope: .github/scripts/pr-pipeline/resolve-merge.sh .github/scripts/pr-pipeline/resolve-unblock.sh .github/scripts/pr-pipeline/lib-verdict.sh .github/scripts/pr-pipeline/dependabot-policy.mjs .github/scripts/pr-pipeline/resolve-reconcile.test.sh .github/scripts/pr-pipeline/fixtures/*.json .github/scripts/pr-pipeline/fixtures/*.jsonl docs/conventions/pr-pipeline.yaml
set -uo pipefail
unset RUNNER_TEMP GITHUB_RUN_ID GITHUB_WORKFLOW_REF

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
FIX_DIR="$SELF_DIR/fixtures"
# shellcheck source=/dev/null
. "$REPO_ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/resolve-reconcile-pr-pipeline.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT
RESOLVE_STDERR="$TMP_ROOT/resolve-stderr.txt"

mkdir -p "$TMP_ROOT/bin"
cat <<'EOF' >"$TMP_ROOT/bin/gh"
#!/usr/bin/env bash
set -euo pipefail
shift
[[ "${1:-}" != "-i" ]] || shift
if [[ "${1:-}" == "graphql" ]]; then
  cat "$MOCK_GQL_FILE"
  exit 0
fi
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
  repos/*/pulls/*) cat "$MOCK_PR_FILE" ;;
  repos/*/actions/runs/*/rerun-failed-jobs)
    printf '%s %s\n' "$method" "$endpoint" >>"${MOCK_RERUN_LOG:-/dev/null}"
    [[ -z "${MOCK_RERUN_FAIL:-}" ]] || exit 1
    echo '{}'
    ;;
  repos/*/actions/runs/*/attempts/1/jobs*)
    if [[ -n "${MOCK_JOBS_NOOP_RUN_ID:-}" && "$endpoint" == *"/runs/${MOCK_JOBS_NOOP_RUN_ID}/"* ]]; then
      cat "$MOCK_JOBS_NOOP_FILE"
    elif [[ -n "${MOCK_PRC_ATT1_JOBS_FAIL:-}" && "$endpoint" == *"/runs/${MOCK_PRC_RUN_ID:-none}/"* ]]; then
      exit 1
    elif [[ -n "${MOCK_PRC_ATT1_JOBS_FILE:-}" && "$endpoint" == *"/runs/${MOCK_PRC_RUN_ID:-none}/"* ]]; then
      cat "$MOCK_PRC_ATT1_JOBS_FILE"
    elif [[ -n "${MOCK_PRC_CONTRACT_JOBS_FILE:-}" && "$endpoint" == *"/runs/${MOCK_PRC_CONTRACT_RUN_ID:-none}/"* ]]; then
      cat "$MOCK_PRC_CONTRACT_JOBS_FILE"
    elif [[ -n "${MOCK_PRC_JOBS_FILE:-}" && "$endpoint" == *"/runs/${MOCK_PRC_RUN_ID:-none}/"* ]]; then
      cat "$MOCK_PRC_JOBS_FILE"
    else
      cat "$MOCK_JOBS_FILE"
    fi
    ;;
  repos/*/actions/runs/*/attempts/*/jobs*)
    if [[ -n "${MOCK_JOBS_NOOP_RUN_ID:-}" && "$endpoint" == *"/runs/${MOCK_JOBS_NOOP_RUN_ID}/"* ]]; then
      cat "$MOCK_JOBS_NOOP_FILE"
    elif [[ -n "${MOCK_PRC_CONTRACT_JOBS_FILE:-}" && "$endpoint" == *"/runs/${MOCK_PRC_CONTRACT_RUN_ID:-none}/"* ]]; then
      cat "$MOCK_PRC_CONTRACT_JOBS_FILE"
    elif [[ -n "${MOCK_PRC_JOBS_FILE:-}" && "$endpoint" == *"/runs/${MOCK_PRC_RUN_ID:-none}/"* ]]; then
      cat "$MOCK_PRC_JOBS_FILE"
    else
      cat "$MOCK_JOBS_FILE"
    fi
    ;;
  repos/*/actions/runs/*/jobs*)
    if [[ -n "${MOCK_JOBS_NOOP_RUN_ID:-}" && "$endpoint" == *"/runs/${MOCK_JOBS_NOOP_RUN_ID}/"* ]]; then
      cat "$MOCK_JOBS_NOOP_FILE"
    elif [[ -n "${MOCK_PRC_JOBS_FILE:-}" && "$endpoint" == *"/runs/${MOCK_PRC_RUN_ID:-none}/"* ]]; then
      cat "$MOCK_PRC_JOBS_FILE"
    else
      cat "$MOCK_JOBS_FILE"
    fi
    ;;
  repos/*/actions/runs/*/artifacts*) cat "$MOCK_ARTIFACTS_FILE" ;;
  repos/*/actions/artifacts/*/zip) cat "$MOCK_ARTIFACT_ZIP_FILE" ;;
  repos/*/actions/runs/*) cat "$MOCK_RUN_FILE" ;;
  repos/*/actions/workflows/pr-require-checks.yml/runs*)
    [[ -z "${MOCK_PRC_RUNS_FAIL:-}" ]] || exit 1
    if [[ -n "${MOCK_PRC_RUNS_FILE:-}" ]]; then
      cat "$MOCK_PRC_RUNS_FILE"
    else
      echo '{"workflow_runs":[]}'
    fi
    ;;
  repos/*/actions/workflows/on-pull-request-review.yml/runs*) cat "$MOCK_RUNS_FILE" ;;
  repos/*/check-suites/*/check-runs*) cat "$MOCK_CHECKS_FILE" ;;
  *) echo "unexpected gh api endpoint: $endpoint" >&2; exit 2 ;;
esac
EOF
chmod +x "$TMP_ROOT/bin/gh"

REPO="melodic-software/claude-code-plugins"
SHA="$(jq -r '.head.sha' "$FIX_DIR/pr-21065.json")"
RUN_ID="$(jq -r '.id' "$FIX_DIR/workflow-run-47405314875.json")"
PRC_RUN_ID="99112233"
PRC_CONTRACT_RUN_ID="99112299"
PRC_OLDER_FULL_ID="99112211"

write_json() {
  local name="$1"
  cat >"$TMP_ROOT/$name"
  printf '%s\n' "$TMP_ROOT/$name"
}

make_telemetry_zip() {
  local src="$1" dst="$TMP_ROOT/$2"
  python3 -c '
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as zf:
    zf.write(sys.argv[2], "telemetry.jsonl")
' "$dst" "$src"
  printf '%s\n' "$dst"
}

TRUSTED_ACTORS_JSON="$(
  write_json trusted-actors.json <<'JSON'
{"version":1,"actors":[{"id":153232337,"kind":"human"}]}
JSON
)"
PR_VALID="$(write_json pr-valid.json <"$FIX_DIR/pr-21065.json")"
RUN_PASS="$(jq '.conclusion = "success"' "$FIX_DIR/workflow-run-47405314875.json" | write_json run-pass.json)"
RUN_SIGNAL_PASS="$(jq '.path = ".github/workflows/on-review-signal.yml" | .event = "pull_request_review" | .conclusion = "success" | .actor.id = 153232337 | .triggering_actor.id = 153232337' "$FIX_DIR/workflow-run-47405314875.json" | write_json run-signal-pass.json)"
JOBS_PASS="$(write_json jobs-pass.json <"$FIX_DIR/jobs-47405314875.json")"
CHECKS_PASS="$(write_json checks-pass.json <"$FIX_DIR/check-runs-128195815879-verdict.json")"
ARTIFACTS_VALID="$(jq '.artifacts = [.artifacts[] | .expired = false]' "$FIX_DIR/artifacts-47405314875.json" | write_json artifacts-valid.json)"
TELEMETRY_PASS="$(jq -c --arg run "$RUN_ID" --arg pr 21065 --arg repo_url "https://github.com/$REPO" '
  if .schemaVersion == 1 then
    .runRef.id = $run
    | .runRef.url = "\($repo_url)/actions/runs/\($run)"
    | .dispatchMetadata.runId = $run
    | .workItemRef.id = $pr
    | .workItemRef.url = "\($repo_url)/pull/\($pr)"
    | .dispatchMetadata.entityId = $pr
  elif .resourceSpans then
    (.resourceSpans[0].scopeSpans[0].spans[0].attributes[] | select(.key == "cicd.pipeline.run.id") | .value.stringValue) = $run
    | (.resourceSpans[0].scopeSpans[0].spans[0].attributes[] | select(.key == "automation.entity.id") | .value.stringValue) = $pr
  else . end' "$FIX_DIR/telemetry-49929971609.jsonl" | write_json telemetry-pass.jsonl)"
ZIP_PASS="$(make_telemetry_zip "$TELEMETRY_PASS" telemetry-pass.zip)"

RUNS_EMPTY="$(printf '{"workflow_runs":[]}\n' | write_json runs-empty.json)"
RUNS_REVIEW_PASSED="$(jq '.workflow_runs[0].status = "completed" | .workflow_runs[0].conclusion = "success"' "$FIX_DIR/workflow-runs-21065.json" | write_json runs-review-passed.json)"
PRC_JOBS_ONLY_CI="$(jq '.jobs[0].name = "Test Node" | .jobs[0].conclusion = "success" | .jobs[1].name = "CI Status" | .jobs[1].conclusion = "failure" | .jobs[1].run_attempt = 1' "$FIX_DIR/jobs-47405314875.json" | write_json prc-jobs-only-ci.json)"
PRC_JOBS_ONLY_CI_ATT2="$(jq '.jobs[1].run_attempt = 2' "$PRC_JOBS_ONLY_CI" | write_json prc-jobs-only-ci-att2.json)"
PRC_JOBS_OTHER_FAIL="$(jq '.jobs[0].conclusion = "failure"' "$PRC_JOBS_ONLY_CI" | write_json prc-jobs-other-fail.json)"
PRC_JOBS_CONTRACT_ONLY="$(jq '.jobs[0].name = "Test Node" | .jobs[0].conclusion = "skipped" | .jobs[1].name = "CI Status" | .jobs[1].conclusion = "failure" | .jobs[1].run_attempt = 1' "$FIX_DIR/jobs-47405314875.json" | write_json prc-jobs-contract-only.json)"

PRC_RUNS_CONTRACT_OVER_FULL="$(jq --argjson full_id "$PRC_RUN_ID" --argjson contract_id "$PRC_CONTRACT_RUN_ID" '
  .workflow_runs = [
    (.workflow_runs[0] | .id = $contract_id | .name = "PR Require Checks" | .path = ".github/workflows/pr-require-checks.yml" | .event = "pull_request" | .status = "completed" | .conclusion = "failure" | .run_attempt = 1 | .pull_requests = []),
    (.workflow_runs[0] | .id = $full_id | .name = "PR Require Checks" | .path = ".github/workflows/pr-require-checks.yml" | .event = "pull_request" | .status = "completed" | .conclusion = "failure" | .run_attempt = 1 | .pull_requests = [])
  ]' "$FIX_DIR/workflow-runs-21065.json" | write_json prc-runs-contract-over-full.json)"

PRC_RUNS_FULL_FAIL_OVER_OLDER="$(jq --argjson newer_id "$PRC_CONTRACT_RUN_ID" --argjson older_id "$PRC_OLDER_FULL_ID" '
  .workflow_runs = [
    (.workflow_runs[0] | .id = $newer_id | .name = "PR Require Checks" | .path = ".github/workflows/pr-require-checks.yml" | .event = "pull_request" | .status = "completed" | .conclusion = "failure" | .run_attempt = 1),
    (.workflow_runs[0] | .id = $older_id | .name = "PR Require Checks" | .path = ".github/workflows/pr-require-checks.yml" | .event = "pull_request" | .status = "completed" | .conclusion = "failure" | .run_attempt = 1)
  ]' "$FIX_DIR/workflow-runs-21065.json" | write_json prc-runs-full-fail-over-older.json)"

PRC_RUNS_SUCCESS_NEWEST="$(jq --argjson id "$PRC_RUN_ID" \
  '.workflow_runs[0] |= (.id = $id | .name = "PR Require Checks" | .path = ".github/workflows/pr-require-checks.yml" | .event = "pull_request" | .status = "completed" | .conclusion = "success" | .run_attempt = 1)' \
  "$FIX_DIR/workflow-runs-21065.json" | write_json prc-runs-success-newest.json)"

GQL_CLEAN_PASS="$(jq '.data.repository.pullRequest.author.databaseId = 153232337 | .data.repository.pullRequest.files.nodes = [{"path":"plugins/review/README.md"}] | .data.repository.pullRequest.reviewThreads.nodes = [{"isResolved":true,"comments":{"nodes":[{"author":{"__typename":"Bot","databaseId":199175422}}]}}]' "$FIX_DIR/gql-pr-21065.json" | write_json gql-clean-pass.json)"
GQL_UNRESOLVED="$(jq '.data.repository.pullRequest.reviewThreads.nodes = [{"isResolved":false,"comments":{"nodes":[{"author":{"__typename":"Bot","databaseId":199175422}}]}}]' "$GQL_CLEAN_PASS" | write_json gql-unresolved.json)"
GQL_IN_QUEUE="$(jq '.data.repository.pullRequest.isInMergeQueue = true' "$GQL_CLEAN_PASS" | write_json gql-in-queue.json)"
GQL_MERGE_CLEAN="$(jq '.data.repository.pullRequest.mergeStateStatus = "CLEAN"' "$GQL_CLEAN_PASS" | write_json gql-merge-clean.json)"
GQL_MERGE_CLEAN_UNRESOLVED="$(jq '.data.repository.pullRequest.mergeStateStatus = "CLEAN"' "$GQL_UNRESOLVED" | write_json gql-merge-clean-unresolved.json)"

run_resolve() {
  local script="$1"
  shift
  local out_file="$TMP_ROOT/out.$$.$RANDOM"
  : >"$out_file"
  PATH="$TMP_ROOT/bin:$PATH" GITHUB_REPOSITORY="$REPO" GITHUB_OUTPUT="$out_file" \
    TRUSTED_ACTORS_FILE="$TRUSTED_ACTORS_JSON" PIPELINE_CONFIG_FILE="$REPO_ROOT/docs/conventions/pr-pipeline.yaml" \
    "$@" bash "$SELF_DIR/$script" >/dev/null 2>"$RESOLVE_STDERR"
  cat "$out_file"
}

assert_has() {
  local content="$1" needle="$2" desc="$3"
  if grep -qFx "$needle" <<<"$content"; then
    ok "$desc"
  else
    fail "$desc (missing '$needle' in: $content)"
  fi
}

RERUN_LOG="$TMP_ROOT/reruns.log"

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_CONTRACT_OVER_FULL" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" \
  MOCK_PRC_CONTRACT_RUN_ID="$PRC_CONTRACT_RUN_ID" MOCK_PRC_CONTRACT_JOBS_FILE="$PRC_JOBS_CONTRACT_ONLY" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=pass" "merge passes when unlabeled contract-only run sits after full failed run"
if grep -qF "POST repos/$REPO/actions/runs/$PRC_RUN_ID/rerun-failed-jobs" "$RERUN_LOG" && ! grep -qF "runs/$PRC_CONTRACT_RUN_ID/" "$RERUN_LOG"; then
  ok "merge skips contract-only unlabeled run and empty pull_requests to rerun the full PR Require Checks run"
else
  fail "expected rerun only on full run $PRC_RUN_ID, got: $(cat "$RERUN_LOG")"
fi

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUNS_FILE="$RUNS_REVIEW_PASSED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_CONTRACT_OVER_FULL" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" \
  MOCK_PRC_CONTRACT_RUN_ID="$PRC_CONTRACT_RUN_ID" MOCK_PRC_CONTRACT_JOBS_FILE="$PRC_JOBS_CONTRACT_ONLY" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_dispatch INPUT_PR=21065)"
assert_has "$res" "pipeline-outcome=pass" "workflow_dispatch merge resolves pass"
if grep -qF "POST repos/$REPO/actions/runs/$PRC_RUN_ID/rerun-failed-jobs" "$RERUN_LOG"; then
  ok "workflow_dispatch merge reconciles stale-red CI Status on full PR Require Checks run"
else
  fail "expected workflow_dispatch merge to rerun full run $PRC_RUN_ID, got: $(cat "$RERUN_LOG")"
fi

: >"$RERUN_LOG"
run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_FULL_FAIL_OVER_OLDER" MOCK_PRC_RUN_ID="$PRC_OLDER_FULL_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" \
  MOCK_PRC_CONTRACT_RUN_ID="$PRC_CONTRACT_RUN_ID" MOCK_PRC_CONTRACT_JOBS_FILE="$PRC_JOBS_OTHER_FAIL" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success >/dev/null
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "merge stops at newer full run with real test failure instead of falling back to an older run"
else
  fail "unexpected rerun when newer full run failed a non-CI-Status job: $(cat "$RERUN_LOG")"
fi

: >"$RERUN_LOG"
run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_SUCCESS_NEWEST" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success >/dev/null
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "merge does not rerun when newest PR Require Checks run already succeeded"
else
  fail "unexpected rerun when newest run already succeeded: $(cat "$RERUN_LOG")"
fi

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_IN_QUEUE" MOCK_JOBS_FILE="$PRC_JOBS_OTHER_FAIL" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips PR already in the merge queue"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_MERGE_CLEAN" MOCK_JOBS_FILE="$PRC_JOBS_OTHER_FAIL" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips PR already CLEAN and mergeable with zero actionable review feedback"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_MERGE_CLEAN_UNRESOLVED" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock still proceeds on CLEAN PR when an unresolved trusted review thread exists"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_JOBS_FILE="$PRC_JOBS_CONTRACT_ONLY" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips contract-only PR Require Checks failure where no test lane ran"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_RUNS_FILE="$RUNS_REVIEW_PASSED" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips attempt-1 CI Status-only failure after Review Pull Request already succeeded"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI_ATT2" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_RUNS_FILE="$RUNS_REVIEW_PASSED" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock proceeds on attempt-2 CI Status-only failure after review passed"

PRC_JOBS_ATT2_CI_ONLY="$(jq '.total_count = 1 | .jobs = [(.jobs[1] | .name = "CI Status" | .conclusion = "failure" | .run_attempt = 2)]' "$FIX_DIR/jobs-47405314875.json" | write_json prc-jobs-att2-ci-only.json)"
PRC_RUNS_ATT2="$(jq --argjson id "$PRC_RUN_ID" \
  '.workflow_runs[0] |= (.id = $id | .name = "PR Require Checks" | .path = ".github/workflows/pr-require-checks.yml" | .event = "pull_request" | .status = "completed" | .conclusion = "failure" | .run_attempt = 2 | .pull_requests = [])' \
  "$FIX_DIR/workflow-runs-21065.json" | write_json prc-runs-att2.json)"

: >"$RERUN_LOG"
run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_ATT2" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ATT2_CI_ONLY" MOCK_PRC_ATT1_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success >/dev/null
if grep -qF "POST repos/$REPO/actions/runs/$PRC_RUN_ID/rerun-failed-jobs" "$RERUN_LOG"; then
  ok "merge checks attempt 1 jobs so attempt-2 full run with only CI Status job is not misclassified as contract-only"
else
  fail "expected rerun on attempt-2 full run $PRC_RUN_ID, got: $(cat "$RERUN_LOG")"
fi

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ATT2_CI_ONLY" MOCK_PRC_ATT1_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_RUNS_FILE="$RUNS_REVIEW_PASSED" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock checks attempt 1 jobs so attempt-2 full run with only CI Status job still proceeds"

PRC_RUN_CONTRACT_FAIL="$(jq '.workflow_runs[0]' "$PRC_RUNS_CONTRACT_OVER_FULL" | write_json prc-run-contract-fail.json)"
: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$PRC_RUN_CONTRACT_FAIL" MOCK_RUNS_FILE="$RUNS_REVIEW_PASSED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_CONTRACT_OVER_FULL" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" \
  MOCK_PRC_CONTRACT_RUN_ID="$PRC_CONTRACT_RUN_ID" MOCK_PRC_CONTRACT_JOBS_FILE="$PRC_JOBS_CONTRACT_ONLY" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_CONTRACT_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=failure)"
assert_has "$res" "proceed=false" "failed contract-only PR Require Checks reconciliation never invokes merge directly"
if grep -qF "POST repos/$REPO/actions/runs/$PRC_RUN_ID/rerun-failed-jobs" "$RERUN_LOG" && ! grep -qF "runs/$PRC_CONTRACT_RUN_ID/" "$RERUN_LOG"; then
  ok "failed contract-only PR Require Checks after passing review falls back to rerunning the full run"
else
  fail "expected fallback rerun on full run $PRC_RUN_ID, got: $(cat "$RERUN_LOG")"
fi

JOBS_VERDICT_FAIL="$(jq '(.jobs[] | select(.name == "Review Pull Request / Publish Pipeline Verdict") | .conclusion) = "failure"' "$JOBS_PASS" | write_json jobs-verdict-fail.json)"
res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_MERGE_CLEAN" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_VERDICT_FAIL" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock still proceeds on CLEAN PR when Review Pull Request reports a failing verdict"

PRC_RUNS_IN_PROGRESS_OVER_FAIL="$(jq --argjson newer_id "$PRC_CONTRACT_RUN_ID" --argjson older_id "$PRC_RUN_ID" '
  .workflow_runs = [
    (.workflow_runs[0] | .id = $newer_id | .name = "PR Require Checks" | .path = ".github/workflows/pr-require-checks.yml" | .event = "pull_request" | .status = "in_progress" | .conclusion = null | .run_attempt = 1),
    (.workflow_runs[0] | .id = $older_id | .name = "PR Require Checks" | .path = ".github/workflows/pr-require-checks.yml" | .event = "pull_request" | .status = "completed" | .conclusion = "failure" | .run_attempt = 1)
  ]' "$FIX_DIR/workflow-runs-21065.json" | write_json prc-runs-in-progress-over-fail.json)"
: >"$RERUN_LOG"
run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_IN_PROGRESS_OVER_FAIL" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success >/dev/null
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "merge stops at newer in_progress PR Require Checks run instead of rerunning an older failed run"
else
  fail "unexpected rerun when a newer PR Require Checks run is in_progress: $(cat "$RERUN_LOG")"
fi

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FAIL=1 MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge still proceeds when pr-require-checks runs listing transiently fails"
assert_has "$res" "pipeline-outcome=pass" "merge keeps passing verdict when pr-require-checks runs listing transiently fails"

PRC_RUNS_ATT2_OVER_OLDER="$(jq --argjson newer_id "$PRC_RUN_ID" --argjson older_id "$PRC_OLDER_FULL_ID" '
  .workflow_runs = [
    (.workflow_runs[0] | .id = $newer_id | .name = "PR Require Checks" | .path = ".github/workflows/pr-require-checks.yml" | .event = "pull_request" | .status = "completed" | .conclusion = "failure" | .run_attempt = 2 | .pull_requests = []),
    (.workflow_runs[0] | .id = $older_id | .name = "PR Require Checks" | .path = ".github/workflows/pr-require-checks.yml" | .event = "pull_request" | .status = "completed" | .conclusion = "failure" | .run_attempt = 1 | .pull_requests = [])
  ]' "$FIX_DIR/workflow-runs-21065.json" | write_json prc-runs-att2-over-older.json)"
PRC_RUN_ATT2_FAIL="$(jq '.workflow_runs[0]' "$PRC_RUNS_ATT2_OVER_OLDER" | write_json prc-run-att2-fail.json)"

: >"$RERUN_LOG"
run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_ATT2_OVER_OLDER" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ATT2_CI_ONLY" MOCK_PRC_ATT1_JOBS_FAIL=1 \
  MOCK_PRC_CONTRACT_RUN_ID="$PRC_OLDER_FULL_ID" MOCK_PRC_CONTRACT_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success >/dev/null
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "merge fails closed as ineligible when attempt-1 jobs fetch fails on attempt-2 run instead of rerunning an older run"
else
  fail "unexpected rerun when attempt-1 jobs fetch failed on attempt-2 run: $(cat "$RERUN_LOG")"
fi

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$PRC_RUN_ATT2_FAIL" MOCK_RUNS_FILE="$RUNS_REVIEW_PASSED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_ATT2_OVER_OLDER" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ATT2_CI_ONLY" MOCK_PRC_ATT1_JOBS_FAIL=1 \
  MOCK_PRC_CONTRACT_RUN_ID="$PRC_OLDER_FULL_ID" MOCK_PRC_CONTRACT_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=failure)"
assert_has "$res" "proceed=false" "failed attempt-2 PR Require Checks with unreadable attempt-1 jobs does not invoke merge directly"
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "failed attempt-2 PR Require Checks fails closed as ineligible instead of falling back to older run when attempt-1 jobs fetch fails"
else
  fail "unexpected fallback rerun on failed attempt-2 PR Require Checks when attempt-1 jobs fetch failed: $(cat "$RERUN_LOG")"
fi

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_JOBS_FILE="$PRC_JOBS_ATT2_CI_ONLY" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_ATT1_JOBS_FAIL=1 MOCK_RUNS_FILE="$RUNS_REVIEW_PASSED" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock fails closed (proceeds instead of skipping as contract-only) when attempt-1 jobs fetch fails on attempt-2 run"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_JOBS_FILE="$PRC_JOBS_ATT2_CI_ONLY" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_ATT1_JOBS_FILE="$PRC_JOBS_CONTRACT_ONLY" MOCK_RUNS_FILE="$RUNS_REVIEW_PASSED" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock still skips attempt-2 run when attempt-1 jobs prove it was contract-only"

res="$(run_resolve resolve-unblock.sh env \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request WR_CONCLUSION=startup_failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips startup_failure on on-pull-request-review.yml"

res="$(run_resolve resolve-unblock.sh env \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=stale WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips stale conclusion on pr-require-checks.yml"

res="$(run_resolve resolve-unblock.sh env \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=schedule WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips schedule workflow_run on pr-require-checks.yml"

res="$(run_resolve resolve-unblock.sh env \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="outsider/claude-code-plugins" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips fork WR_HEAD_REPO on pr-require-checks.yml"

NOOP_TWIN_ID=$((RUN_ID + 500))
JOBS_NOOP_SKIPPED="$FIX_DIR/jobs-50309806716-noop.json"
JOBS_FAIL="$(jq '.jobs[1].conclusion = "failure"' "$FIX_DIR/jobs-47405314875.json" | write_json jobs-fail.json)"
CHECKS_FAIL="$(jq '.check_runs[0].conclusion = "failure"' "$CHECKS_PASS" | write_json checks-fail.json)"
RUNS_NOOP_OVER_FAIL="$(jq --argjson noop_id "$NOOP_TWIN_ID" '
  .workflow_runs = [
    (.workflow_runs[0] | .id = $noop_id | .event = "pull_request_target" | .status = "completed" | .conclusion = "success"),
    (.workflow_runs[0] | .status = "completed" | .conclusion = "failure")
  ] | .total_count = 2
' "$FIX_DIR/workflow-runs-21065.json" | write_json runs-noop-over-fail.json)"
res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" \
  MOCK_JOBS_NOOP_RUN_ID="$NOOP_TWIN_ID" MOCK_JOBS_NOOP_FILE="$JOBS_NOOP_SKIPPED" MOCK_JOBS_FILE="$JOBS_FAIL" MOCK_CHECKS_FILE="$CHECKS_FAIL" MOCK_RUNS_FILE="$RUNS_NOOP_OVER_FAIL" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock ignores newer no-op review twin so it cannot mask an older failed review run"

test_harness::report
