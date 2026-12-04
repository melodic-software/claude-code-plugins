#!/usr/bin/env bash
# test-scope: .github/scripts/factory-pr-pipeline/*.sh .github/scripts/factory-pr-pipeline/fixtures/*.json .github/scripts/factory-pr-pipeline/fixtures/*.jsonl
set -uo pipefail
unset RUNNER_TEMP GITHUB_RUN_ID GITHUB_WORKFLOW_REF

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
FIX_DIR="$SELF_DIR/fixtures"
# shellcheck source=/dev/null
. "$REPO_ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/resolve-factory-pipeline.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

mkdir -p "$TMP_ROOT/bin"
cat <<'EOF' >"$TMP_ROOT/bin/gh"
#!/usr/bin/env bash
set -euo pipefail
shift
[[ "${1:-}" != "-i" ]] || shift
if [[ "${1:-}" == "graphql" ]]; then
  cursor=""
  for arg in "$@"; do
    [[ "$arg" == cursor=* ]] && cursor="${arg#cursor=}"
  done
  if [[ -n "$cursor" && -n "${MOCK_GQL_PAGE2_FILE:-}" ]]; then
    cat "$MOCK_GQL_PAGE2_FILE"
  else
    cat "$MOCK_GQL_FILE"
  fi
  exit 0
fi
endpoint=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --jq | --arg | --argjson) shift 2 ;;
    --paginate) shift ;;
    -*) shift ;;
    *) endpoint="$1"; break ;;
  esac
done
case "$endpoint" in
  repos/*/commits/*/pulls*) cat "$MOCK_COMMIT_PULLS_FILE" ;;
  repos/*/pulls/*) cat "$MOCK_PR_FILE" ;;
  repos/*/actions/runs/*/jobs*) cat "$MOCK_JOBS_FILE" ;;
  repos/*/actions/runs/*/artifacts*) cat "$MOCK_ARTIFACTS_FILE" ;;
  repos/*/actions/artifacts/*/zip) cat "$MOCK_ARTIFACT_ZIP_FILE" ;;
  repos/*/actions/runs/*) cat "$MOCK_RUN_FILE" ;;
  repos/*/actions/workflows/factory-pr-pipeline.yml/runs*) cat "$MOCK_RUNS_FILE" ;;
  repos/*/check-suites/*/check-runs*) cat "$MOCK_CHECKS_FILE" ;;
  *) echo "unexpected gh api endpoint: $endpoint" >&2; exit 2 ;;
esac
EOF
chmod +x "$TMP_ROOT/bin/gh"

REPO="melodic-software/claude-code-plugins"
SHA="$(jq -r '.head.sha' "$FIX_DIR/pr-21065.json")"
OLD_SHA="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
RUN_ID="$(jq -r '.id' "$FIX_DIR/workflow-run-47405314875.json")"

write_json() {
  local name="$1"
  cat >"$TMP_ROOT/$name"
  printf '%s\n' "$TMP_ROOT/$name"
}

make_telemetry_zip() {
  local src="$1" dst="$TMP_ROOT/$2" member="${3:-factory-pr-pipeline-telemetry.jsonl}"
  python3 -c '
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as zf:
    zf.write(sys.argv[2], sys.argv[3])
' "$dst" "$src" "$member"
  printf '%s\n' "$dst"
}

PR_VALID="$(write_json pr-valid.json <"$FIX_DIR/pr-21065.json")"
PR_FORK="$(jq '.head.repo.full_name = "fork/claude-code-plugins"' "$PR_VALID" | write_json pr-fork.json)"
PR_DRAFT="$(jq '.draft = true' "$PR_VALID" | write_json pr-draft.json)"
PR_CLOSED="$(jq '.state = "closed"' "$PR_VALID" | write_json pr-closed.json)"

RUN_PASS="$(jq '.conclusion = "success"' "$FIX_DIR/workflow-run-47405314875.json" | write_json run-pass.json)"
RUN_PASS_ATTEMPT2="$(jq '.run_attempt = 2' "$RUN_PASS" | write_json run-pass-attempt2.json)"
RUN_FAIL="$(jq '.conclusion = "failure"' "$FIX_DIR/workflow-run-47405314875.json" | write_json run-fail.json)"
RUN_SPOOFED="$(jq '.referenced_workflows = [{"path":"melodic-software/ci-workflows/.github/workflows/factory-pr-pipeline.yml@feat","ref":"refs/heads/feat"}]' "$RUN_PASS" | write_json run-spoofed.json)"
RUNS_DISPATCH="$(jq '.workflow_runs[0].conclusion = "success"' "$FIX_DIR/workflow-runs-21065.json" | write_json runs-dispatch.json)"
RUNS_EMPTY="$(jq '.total_count = 0 | .workflow_runs = []' "$FIX_DIR/workflow-runs-21065.json" | write_json runs-empty.json)"

JOBS_PASS="$FIX_DIR/jobs-47405314875.json"
JOBS_FAIL="$(jq '(.jobs[] | select(.name == "PR Pipeline / Publish Pipeline Verdict") | .conclusion) = "failure"' "$JOBS_PASS" | write_json jobs-fail.json)"

CHECKS_PASS="$FIX_DIR/check-runs-128195815879-verdict.json"
CHECKS_FAIL="$(jq '.check_runs[0].conclusion = "failure"' "$CHECKS_PASS" | write_json checks-fail.json)"

ARTIFACTS_VALID="$FIX_DIR/artifacts-47405314875.json"
ARTIFACTS_ATTEMPT2="$(jq '(.artifacts[] | select(.name == "factory-telemetry-pr-pipeline-21065-1") | .name) = "factory-telemetry-pr-pipeline-21065-2"' "$ARTIFACTS_VALID" | write_json artifacts-attempt2.json)"
ARTIFACTS_NONE="$(jq '.total_count = 0 | .artifacts = []' "$ARTIFACTS_VALID" | write_json artifacts-none.json)"
ARTIFACTS_EXPIRED="$(jq '(.artifacts[] | select(.name == "factory-telemetry-pr-pipeline-21065-1") | .expired) = true' "$ARTIFACTS_VALID" | write_json artifacts-expired.json)"

TELEMETRY_HOLD="$FIX_DIR/telemetry-47405314875.jsonl"
TELEMETRY_PASS="$(jq -c '
  if .kind == "lane-outcome" then .outcome = "success"
  elif .resourceSpans then
    (.resourceSpans[0].scopeSpans[0].spans[0].attributes[] | select(.key == "cicd.pipeline.task.run.result") | .value.stringValue) = "success"
    | .resourceSpans[0].scopeSpans[0].spans[0].status.code = 1
  else . end' "$TELEMETRY_HOLD" | write_json telemetry-pass.jsonl)"
TELEMETRY_ATTEMPT2="$(jq -c 'if .kind == "lane-outcome" then .runAttempt = 2 else . end' "$TELEMETRY_PASS" | write_json telemetry-attempt2.jsonl)"
TELEMETRY_WRONG_RUN="$(jq -c '
  if .kind == "lane-outcome" then .runId = 99999999999
  elif .resourceSpans then
    (.resourceSpans[0].scopeSpans[0].spans[0].attributes[] | select(.key == "cicd.pipeline.run.id") | .value.stringValue) = "99999999999"
  else . end' "$TELEMETRY_PASS" | write_json telemetry-wrong-run.jsonl)"
TELEMETRY_WRONG_PR="$(jq -c '
  if .kind == "lane-outcome" then .entityId = "99999"
  elif .resourceSpans then
    (.resourceSpans[0].scopeSpans[0].spans[0].attributes[] | select(.key == "factory.entity.id") | .value.stringValue) = "99999"
  else . end' "$TELEMETRY_PASS" | write_json telemetry-wrong-pr.jsonl)"

ZIP_HOLD="$(make_telemetry_zip "$TELEMETRY_HOLD" telemetry-hold.zip)"
ZIP_PASS="$(make_telemetry_zip "$TELEMETRY_PASS" telemetry-pass.zip)"
ZIP_ATTEMPT2="$(make_telemetry_zip "$TELEMETRY_ATTEMPT2" telemetry-attempt2.zip)"
ZIP_WRONG_RUN="$(make_telemetry_zip "$TELEMETRY_WRONG_RUN" telemetry-wrong-run.zip)"
ZIP_WRONG_PR="$(make_telemetry_zip "$TELEMETRY_WRONG_PR" telemetry-wrong-pr.zip)"
ZIP_MISSING_MEMBER="$(make_telemetry_zip "$TELEMETRY_PASS" telemetry-wrong-member.zip other.jsonl)"

GQL_SAFE="$(jq '.data.repository.pullRequest.files.nodes = [{"path":"plugins/example/README.md"}]' "$FIX_DIR/gql-pr-21065.json" | write_json gql-safe.json)"
GQL_CLEAN_PASS="$(jq '.data.repository.pullRequest.reviewThreads.nodes = [{"isResolved":true}]' "$GQL_SAFE" | write_json gql-clean-pass.json)"
GQL_UNRESOLVED="$(jq '.data.repository.pullRequest.reviewThreads.nodes = [{"isResolved":false}]' "$GQL_CLEAN_PASS" | write_json gql-unresolved.json)"
GQL_HOLD_LABEL="$(jq '.data.repository.pullRequest.labels.nodes = [{"name":"needs-human"}]' "$GQL_CLEAN_PASS" | write_json gql-hold-label.json)"
GQL_OUTSIDER="$(jq '.data.repository.pullRequest.authorAssociation = "CONTRIBUTOR"' "$GQL_SAFE" | write_json gql-outsider.json)"
GQL_PAGE1_PAGINATED="$(jq '.data.repository.pullRequest.reviewThreads = {"pageInfo":{"hasNextPage":true,"endCursor":"CUR1"},"nodes":[{"isResolved":true}]}' "$GQL_CLEAN_PASS" | write_json gql-page1.json)"
GQL_PAGE2_UNRESOLVED="$(jq '.data.repository.pullRequest.reviewThreads = {"pageInfo":{"hasNextPage":false,"endCursor":"CUR2"},"nodes":[{"isResolved":false}]}' "$GQL_CLEAN_PASS" | write_json gql-page2.json)"

run_resolve() {
  local script="$1"
  shift
  local out="$TMP_ROOT/out.txt"
  : >"$out"
  PATH="$TMP_ROOT/bin:$PATH" GITHUB_REPOSITORY="$REPO" GITHUB_OUTPUT="$out" "$@" bash "$SELF_DIR/$script" >/dev/null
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

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_NONE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge holds closed when telemetry artifact is missing"
assert_has "$res" "pipeline-outcome=hold" "merge maps missing telemetry artifact to hold"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true when telemetry artifact is absent"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_EXPIRED" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed when telemetry artifact is expired"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true on expired artifact"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_MISSING_MEMBER" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed when telemetry JSONL is missing from zip"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=pass" "merge accepts verified pass telemetry artifact"
assert_has "$res" "verify-hold=false" "merge clears verify-hold on verified pass telemetry artifact"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_HOLD" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge detects hold from captured #21065 telemetry artifact"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true on hold telemetry"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_WRONG_RUN" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed on mismatched telemetry runId"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_WRONG_PR" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed on mismatched telemetry entityId"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_FAIL" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=fail" "merge maps failed Publish Pipeline Verdict job to fail"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true when Publish Pipeline Verdict job fails"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_FAIL" MOCK_JOBS_FILE="$JOBS_FAIL" MOCK_CHECKS_FILE="$CHECKS_FAIL" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=failure)"
assert_has "$res" "pipeline-outcome=fail" "merge maps failed workflow run to pipeline-outcome=fail"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_SPOOFED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge rejects run with unpinned referenced_workflows"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_FORK" EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO=fork/r WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge skips fork workflow_run"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DRAFT" EVENT_NAME=workflow_dispatch INPUT_PR=21065)"
assert_has "$res" "proceed=false" "merge skips draft PR"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_CLOSED" EVENT_NAME=workflow_dispatch INPUT_PR=21065)"
assert_has "$res" "proceed=false" "merge skips closed PR"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUNS_FILE="$RUNS_DISPATCH" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_dispatch INPUT_PR=21065)"
assert_has "$res" "proceed=true" "merge resolves workflow_dispatch run"
assert_has "$res" "pipeline-outcome=pass" "merge workflow_dispatch resolves pass"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUNS_FILE="$RUNS_EMPTY" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" \
  EVENT_NAME=workflow_dispatch INPUT_PR=21065)"
assert_has "$res" "pipeline-outcome=fail" "merge fails closed when workflow_dispatch has no completed pipeline run"

res="$(run_resolve resolve-unblock.sh env EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips green PR Require Checks without querying"

res="$(run_resolve resolve-unblock.sh env EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/untrusted.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips spoofed workflow path"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips clean Factory PR Pipeline with 0 unresolved threads and pass telemetry"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS_ATTEMPT2" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_ATTEMPT2" MOCK_ARTIFACT_ZIP_FILE="$ZIP_ATTEMPT2" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock preserves run_attempt=2 from run_json when verifying telemetry artifact"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_FAIL" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock preserves check_suite_id from run_json and proceeds when verdict check run fails"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_HOLD" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock proceeds on hold telemetry artifact even when conclusion is success"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_UNRESOLVED" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock proceeds when unresolved review thread exists"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_PAGE1_PAGINATED" MOCK_GQL_PAGE2_FILE="$GQL_PAGE2_UNRESOLVED" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock paginates reviewThreads past page 1 and detects unresolved thread on page 2"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$FIX_DIR/gql-pr-21065.json" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips PR modifying protected workflow or .factory.json paths"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_OUTSIDER" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips untrusted PR author"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_HOLD_LABEL" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips PR carrying needs-human hold label"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$OLD_SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips stale workflow_run head"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock proceeds on failing PR Require Checks"
assert_has "$res" "pr-number=21065" "unblock emits pr-number=21065"

test_harness::report
