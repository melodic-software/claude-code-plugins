#!/usr/bin/env bash
# test-scope: .github/scripts/pr-pipeline/*.sh .github/scripts/pr-pipeline/*.mjs .github/scripts/pr-pipeline/fixtures/*.json .github/scripts/pr-pipeline/fixtures/*.jsonl docs/conventions/pr-pipeline.yaml
set -uo pipefail
unset RUNNER_TEMP GITHUB_RUN_ID GITHUB_WORKFLOW_REF

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
FIX_DIR="$SELF_DIR/fixtures"
# shellcheck source=/dev/null
. "$REPO_ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/resolve-pr-pipeline.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT
RESOLVE_STDERR="$TMP_ROOT/resolve-stderr.txt"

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
  repos/*/commits/*/check-runs*) cat "$MOCK_COMMIT_CHECKS_FILE" ;;
  repos/*/pulls/*/commits*) cat "$MOCK_PR_COMMITS_FILE" ;;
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
  repos/*/actions/runs/*/jobs*)
    if [[ -n "${MOCK_JOBS_NOOP_RUN_ID:-}" && "$endpoint" == *"/runs/${MOCK_JOBS_NOOP_RUN_ID}/"* ]]; then
      cat "$MOCK_JOBS_NOOP_FILE"
      exit 0
    fi
    if [[ -n "${MOCK_JOBS_ONCE:-}" ]]; then
      [[ ! -e "$MOCK_JOBS_ONCE" ]] || exit 1
      : >"$MOCK_JOBS_ONCE"
    fi
    cat "$MOCK_JOBS_FILE"
    ;;
  repos/*/actions/runs/*/artifacts*) cat "$MOCK_ARTIFACTS_FILE" ;;
  repos/*/actions/artifacts/*/zip)
    if [[ -n "${MOCK_CTX_ARTIFACT_ID:-}" && "$endpoint" == *"/artifacts/${MOCK_CTX_ARTIFACT_ID}/zip" ]]; then
      [[ -n "${MOCK_CTX_ARTIFACT_ZIP_FILE:-}" ]] || exit 1
      cat "$MOCK_CTX_ARTIFACT_ZIP_FILE"
    else
      cat "$MOCK_ARTIFACT_ZIP_FILE"
    fi
    ;;
  repos/*/actions/runs/*) cat "$MOCK_RUN_FILE" ;;
  repos/*/actions/workflows/pr-require-checks.yml/runs*)
    if [[ -n "${MOCK_PRC_RUNS_FILE:-}" ]]; then
      cat "$MOCK_PRC_RUNS_FILE"
    else
      echo '{"workflow_runs":[]}'
    fi
    ;;
  repos/*/actions/workflows/on-pull-request-review.yml/runs*) cat "$MOCK_RUNS_FILE" ;;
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
  local src="$1" dst="$TMP_ROOT/$2" member="${3:-telemetry.jsonl}"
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
PR_NO_BASE="$(jq 'del(.base.ref)' "$PR_VALID" | write_json pr-no-base.json)"

RUN_PASS="$(jq '.conclusion = "success"' "$FIX_DIR/workflow-run-47405314875.json" | write_json run-pass.json)"
RUN_PASS_ATTEMPT2="$(jq '.run_attempt = 2' "$RUN_PASS" | write_json run-pass-attempt2.json)"
RUN_FAIL="$(jq '.conclusion = "failure"' "$FIX_DIR/workflow-run-47405314875.json" | write_json run-fail.json)"
RUN_SPOOFED="$(jq '.referenced_workflows = [{"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@feat","ref":"refs/heads/feat"}]' "$RUN_PASS" | write_json run-spoofed.json)"
RUNS_DISPATCH="$(jq '.workflow_runs[0].conclusion = "success"' "$FIX_DIR/workflow-runs-21065.json" | write_json runs-dispatch.json)"
RUNS_EMPTY="$(jq '.total_count = 0 | .workflow_runs = []' "$FIX_DIR/workflow-runs-21065.json" | write_json runs-empty.json)"

JOBS_PASS="$FIX_DIR/jobs-47405314875.json"
review_jobs() {
  local name="$1" code="$2" security="$3"
  jq --arg code "$code" --arg security "$security" '
    (.jobs[] | select(.name | startswith("Review Pull Request / Review Code / ") and endswith(" / Run Agent")) | .conclusion) = $code
    | (.jobs[] | select(.name | startswith("Review Pull Request / Review Security / ") and endswith(" / Run Agent")) | .conclusion) = $security
  ' "$JOBS_REVIEWED" | write_json "$name"
}
JOBS_REVIEWED="$FIX_DIR/jobs-49664498092.json"
JOBS_FALLBACK="$(jq '(.jobs[].name | select(endswith(" / Run Agent"))) |= sub("Run Primary"; "Run Fallback")' "$JOBS_REVIEWED" | write_json jobs-fallback.json)"
JOBS_CODE_ONLY="$(review_jobs jobs-code-only.json success skipped)"
JOBS_SECURITY_ONLY="$(review_jobs jobs-security-only.json skipped success)"
JOBS_NO_REVIEW="$(review_jobs jobs-no-review.json skipped skipped)"
JOBS_CANCELLED="$(review_jobs jobs-cancelled.json cancelled success)"
JOBS_FAIL="$(jq '(.jobs[] | select(.name == "Review Pull Request / Publish Pipeline Verdict") | .conclusion) = "failure"' "$JOBS_PASS" | write_json jobs-fail.json)"

CHECKS_PASS="$FIX_DIR/check-runs-128195815879-verdict.json"
CHECKS_FAIL="$(jq '.check_runs[0].conclusion = "failure"' "$CHECKS_PASS" | write_json checks-fail.json)"

ARTIFACTS_VALID="$FIX_DIR/artifacts-47405314875.json"
ARTIFACTS_ATTEMPT2="$(jq '(.artifacts[] | select(.name == "automation-otel-review-21065-47405314875-1") | .name) = "automation-otel-review-21065-47405314875-2"' "$ARTIFACTS_VALID" | write_json artifacts-attempt2.json)"
ARTIFACTS_NONE="$(jq '.total_count = 0 | .artifacts = []' "$ARTIFACTS_VALID" | write_json artifacts-none.json)"
ARTIFACTS_EXPIRED="$(jq '(.artifacts[] | select(.name == "automation-otel-review-21065-47405314875-1") | .expired) = true' "$ARTIFACTS_VALID" | write_json artifacts-expired.json)"

TELEMETRY_HOLD="$FIX_DIR/telemetry-47405314875.jsonl"
TELEMETRY_CAPTURED_PASS="$FIX_DIR/telemetry-49929971609.jsonl"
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
  else . end' "$TELEMETRY_CAPTURED_PASS" | write_json telemetry-pass.jsonl)"
TELEMETRY_NO_BASE="$(jq -c 'if .schemaVersion == 1 then del(.dispatchMetadata.baseRef) else . end' "$TELEMETRY_PASS" | write_json telemetry-no-base.jsonl)"
TELEMETRY_OTHER_BASE="$(jq -c 'if .schemaVersion == 1 then .dispatchMetadata.baseRef = "feat/parent" else . end' "$TELEMETRY_PASS" | write_json telemetry-other-base.jsonl)"
TELEMETRY_TWO_BASES="$(jq -c 'if .schemaVersion == 1 then ., (.dispatchMetadata.baseRef = "release/next") else . end' "$TELEMETRY_PASS" | write_json telemetry-two-bases.jsonl)"
TELEMETRY_TWO_BASES_REVERSED="$(jq -c 'if .schemaVersion == 1 then (.dispatchMetadata.baseRef = "release/next"), . else . end' "$TELEMETRY_PASS" | write_json telemetry-two-bases-reversed.jsonl)"
TELEMETRY_BASE_AND_NO_BASE="$(jq -c 'if .schemaVersion == 1 then ., del(.dispatchMetadata.baseRef) else . end' "$TELEMETRY_PASS" | write_json telemetry-base-and-no-base.jsonl)"
TELEMETRY_ATTEMPT2="$(jq -c 'if .schemaVersion == 1 then .runRef.attempt = 2 | .dispatchMetadata.runAttempt = 2 else . end' "$TELEMETRY_PASS" | write_json telemetry-attempt2.jsonl)"
TELEMETRY_WRONG_RUN="$(jq -c '
  if .schemaVersion == 1 then
    .runRef.id = "99999999999"
    | .dispatchMetadata.runId = 99999999999
  elif .resourceSpans then
    (.resourceSpans[0].scopeSpans[0].spans[0].attributes[] | select(.key == "cicd.pipeline.run.id") | .value.stringValue) = "99999999999"
  else . end' "$TELEMETRY_PASS" | write_json telemetry-wrong-run.jsonl)"
TELEMETRY_WRONG_PR="$(jq -c '
  if .schemaVersion == 1 then
    .workItemRef.id = "99999"
    | .dispatchMetadata.entityId = "99999"
  else . end' "$TELEMETRY_PASS" | write_json telemetry-wrong-pr.jsonl)"

ZIP_HOLD="$(make_telemetry_zip "$TELEMETRY_HOLD" telemetry-hold.zip)"
ZIP_PASS="$(make_telemetry_zip "$TELEMETRY_PASS" telemetry-pass.zip)"
ZIP_LEGACY_MEMBER="$(make_telemetry_zip "$TELEMETRY_PASS" telemetry-legacy-member.zip legacy-pipeline-telemetry.jsonl)"
ZIP_ATTEMPT2="$(make_telemetry_zip "$TELEMETRY_ATTEMPT2" telemetry-attempt2.zip)"
ZIP_WRONG_RUN="$(make_telemetry_zip "$TELEMETRY_WRONG_RUN" telemetry-wrong-run.zip)"
ZIP_WRONG_PR="$(make_telemetry_zip "$TELEMETRY_WRONG_PR" telemetry-wrong-pr.zip)"
ZIP_MISSING_MEMBER="$(make_telemetry_zip "$TELEMETRY_PASS" telemetry-wrong-member.zip other.jsonl)"
ZIP_NO_BASE="$(make_telemetry_zip "$TELEMETRY_NO_BASE" telemetry-no-base.zip)"
ZIP_OTHER_BASE="$(make_telemetry_zip "$TELEMETRY_OTHER_BASE" telemetry-other-base.zip)"
ZIP_TWO_BASES="$(make_telemetry_zip "$TELEMETRY_TWO_BASES" telemetry-two-bases.zip)"
ZIP_TWO_BASES_REVERSED="$(make_telemetry_zip "$TELEMETRY_TWO_BASES_REVERSED" telemetry-two-bases-reversed.zip)"
ZIP_BASE_AND_NO_BASE="$(make_telemetry_zip "$TELEMETRY_BASE_AND_NO_BASE" telemetry-base-and-no-base.zip)"

TRUSTED_ACTORS_FIXTURE="$REPO_ROOT/.github/actions/check-trusted-trigger/fixtures/trusted-actors.json"
PIPELINE_CFG="$REPO_ROOT/docs/conventions/pr-pipeline.yaml"

GQL_SAFE="$(jq '.data.repository.pullRequest.author.databaseId = 153232337 | .data.repository.pullRequest.files.nodes = [{"path":"plugins/example/README.md"}] | .data.repository.pullRequest.latestOpinionatedReviews = {"pageInfo":{"hasNextPage":false},"nodes":[]}' "$FIX_DIR/gql-pr-21065.json" | write_json gql-safe.json)"
GQL_CLEAN_PASS="$(jq '.data.repository.pullRequest.reviewThreads.nodes = [{"isResolved":true,"comments":{"nodes":[{"author":{"__typename":"Bot","databaseId":199175422}}]}}]' "$GQL_SAFE" | write_json gql-clean-pass.json)"
GQL_UNRESOLVED="$(jq '.data.repository.pullRequest.reviewThreads.nodes = [{"isResolved":false,"comments":{"nodes":[{"author":{"__typename":"Bot","databaseId":199175422}}]}}]' "$GQL_CLEAN_PASS" | write_json gql-unresolved.json)"
GQL_UNTRUSTED_THREAD="$(jq '.data.repository.pullRequest.reviewThreads.nodes = [{"isResolved":false,"comments":{"nodes":[{"author":{"__typename":"User","databaseId":9999001}}]}}]' "$GQL_CLEAN_PASS" | write_json gql-untrusted-thread.json)"
GQL_CHANGES_REQUESTED="$(jq --arg sha "$SHA" '.data.repository.pullRequest.latestOpinionatedReviews.nodes = [{"state":"CHANGES_REQUESTED","body":"Fix null check before merge","commit":{"oid":$sha},"author":{"__typename":"User","databaseId":153232337}}]' "$GQL_CLEAN_PASS" | write_json gql-changes-requested.json)"
GQL_CHANGES_REQUESTED_STALE="$(jq --arg sha "$OLD_SHA" '.data.repository.pullRequest.latestOpinionatedReviews.nodes = [{"state":"CHANGES_REQUESTED","body":"Fix null check before merge","commit":{"oid":$sha},"author":{"__typename":"User","databaseId":153232337}}]' "$GQL_CLEAN_PASS" | write_json gql-changes-requested-stale.json)"
GQL_CHANGES_REQUESTED_EMPTY="$(jq --arg sha "$SHA" '.data.repository.pullRequest.latestOpinionatedReviews.nodes = [{"state":"CHANGES_REQUESTED","body":"   ","commit":{"oid":$sha},"author":{"__typename":"User","databaseId":153232337}}]' "$GQL_CLEAN_PASS" | write_json gql-changes-requested-empty.json)"
GQL_CHANGES_REQUESTED_UNTRUSTED="$(jq --arg sha "$SHA" '.data.repository.pullRequest.latestOpinionatedReviews.nodes = [{"state":"CHANGES_REQUESTED","body":"Untrusted review","commit":{"oid":$sha},"author":{"__typename":"User","databaseId":9999001}}]' "$GQL_CLEAN_PASS" | write_json gql-changes-requested-untrusted.json)"
GQL_HOLD_LABEL="$(jq '.data.repository.pullRequest.labels.nodes = [{"name":"needs-human"}]' "$GQL_CLEAN_PASS" | write_json gql-hold-label.json)"
GQL_NEEDS_SESSION_LABEL="$(jq '.data.repository.pullRequest.labels.nodes = [{"name":"needs-session"}]' "$GQL_CLEAN_PASS" | write_json gql-needs-session-label.json)"
GQL_NEEDS_SESSION_UPPER_LABEL="$(jq '.data.repository.pullRequest.labels.nodes = [{"name":"Needs-Session"}]' "$GQL_UNRESOLVED" | write_json gql-needs-session-upper-label.json)"
GQL_OUTSIDER="$(jq '.data.repository.pullRequest.author.databaseId = 9999001' "$GQL_SAFE" | write_json gql-outsider.json)"
GQL_PAGE1_PAGINATED="$(jq '.data.repository.pullRequest.reviewThreads = {"pageInfo":{"hasNextPage":true,"endCursor":"CUR1"},"nodes":[{"isResolved":true,"comments":{"nodes":[{"author":{"__typename":"Bot","databaseId":199175422}}]}}]}' "$GQL_CLEAN_PASS" | write_json gql-page1.json)"
GQL_PAGE2_UNRESOLVED="$(jq '.data.repository.pullRequest.reviewThreads = {"pageInfo":{"hasNextPage":false,"endCursor":"CUR2"},"nodes":[{"isResolved":false,"comments":{"nodes":[{"author":{"__typename":"Bot","databaseId":199175422}}]}}]}' "$GQL_CLEAN_PASS" | write_json gql-page2.json)"

run_resolve() {
  local script="$1"
  shift
  local out="$TMP_ROOT/out.txt"
  : >"$out"
  PATH="$TMP_ROOT/bin:$PATH" GITHUB_REPOSITORY="$REPO" GITHUB_OUTPUT="$out" TRUSTED_ACTORS_FILE="$TRUSTED_ACTORS_FIXTURE" PIPELINE_CONFIG_FILE="$PIPELINE_CFG" "$@" bash "$SELF_DIR/$script" >/dev/null 2>"$RESOLVE_STDERR"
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

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_NONE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge holds closed when telemetry artifact is missing"
assert_has "$res" "pipeline-outcome=hold" "merge maps missing telemetry artifact to hold"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true when telemetry artifact is absent"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_EXPIRED" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed when telemetry artifact is expired"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true on expired artifact"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_MISSING_MEMBER" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed when telemetry JSONL is missing from zip"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=pass" "merge accepts verified pass telemetry artifact"
assert_has "$res" "verify-hold=false" "merge clears verify-hold on verified pass telemetry artifact"
assert_has "$res" "base-ref=main" "merge emits the base branch it read for the PR"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_BASE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge holds a verdict whose record names no base branch"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true when the verdict names no base branch"
assert_has "$(cat "$RESOLVE_STDERR")" "::notice::Review run $RUN_ID does not record the base branch it checked; run a fresh review of #21065." "merge says the review names no base branch"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_BASE_AND_NO_BASE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge holds a verdict whose run has one record naming the base branch and one naming none"
assert_has "$(cat "$RESOLVE_STDERR")" "::notice::Review run $RUN_ID does not record the base branch it checked; run a fresh review of #21065." "merge says a record names no base branch, not that the run names several"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_OTHER_BASE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge holds a verdict recorded for another base branch"
assert_has "$(cat "$RESOLVE_STDERR")" "::notice::Review run $RUN_ID checked #21065 against 'feat/parent', and its base branch is now 'main'; run a fresh review." "merge says the base branch changed since the review"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_TWO_BASES" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge holds a verdict whose run records two base branches"
assert_has "$(cat "$RESOLVE_STDERR")" "::notice::Review run $RUN_ID records more than one base branch for #21065; run a fresh review." "merge says the review records several base branches"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_TWO_BASES_REVERSED" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge holds a verdict whose run records two base branches, the current one last"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_NO_BASE" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge holds a verdict when the pull request base branch is unreadable"
assert_has "$(cat "$RESOLVE_STDERR")" "::notice::Could not read the base branch of #21065; holding the verdict of review run $RUN_ID." "merge says the pull request base branch is unreadable"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUNS_FILE="$RUNS_DISPATCH" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_BASE" \
  EVENT_NAME=workflow_dispatch INPUT_PR=21065)"
assert_has "$res" "pipeline-outcome=hold" "merge workflow_dispatch holds a verdict whose record names no base branch"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_BASE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock still skips a clean pass whose record names no base branch"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_HOLD" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge detects hold from captured #21065 telemetry artifact"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true on hold telemetry"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_LEGACY_MEMBER" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge holds closed when zip only contains legacy telemetry member"
assert_has "$res" "pipeline-outcome=hold" "merge maps missing canonical telemetry.jsonl to hold"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true when canonical telemetry.jsonl is absent"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips clean pass when artifact uses telemetry.jsonl"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_WRONG_RUN" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed on mismatched telemetry runId"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_WRONG_PR" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed on mismatched telemetry entityId"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_FAIL" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=fail" "merge maps failed Publish Pipeline Verdict job to fail"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true when Publish Pipeline Verdict job fails"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_FAIL" MOCK_JOBS_FILE="$JOBS_FAIL" MOCK_CHECKS_FILE="$CHECKS_FAIL" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=failure)"
assert_has "$res" "pipeline-outcome=fail" "merge maps failed workflow run to pipeline-outcome=fail"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_SPOOFED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge rejects run with unpinned referenced_workflows"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_FORK" EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO=fork/r WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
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
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips clean Review Pull Request with 0 unresolved threads and pass telemetry"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS_ATTEMPT2" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_ATTEMPT2" MOCK_ARTIFACT_ZIP_FILE="$ZIP_ATTEMPT2" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock preserves run_attempt=2 from run_json when verifying telemetry artifact"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_FAIL" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock preserves check_suite_id from run_json and proceeds when verdict check run fails"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_HOLD" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock proceeds on hold telemetry artifact even when conclusion is success"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_UNRESOLVED" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock proceeds when unresolved review thread exists"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_PAGE1_PAGINATED" MOCK_GQL_PAGE2_FILE="$GQL_PAGE2_UNRESOLVED" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock paginates reviewThreads past page 1 and detects unresolved thread on page 2"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$FIX_DIR/gql-pr-21065.json" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips PR modifying protected workflow or automation.json paths"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_OUTSIDER" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips untrusted PR author"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_HOLD_LABEL" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips PR carrying needs-human hold label"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_NEEDS_SESSION_LABEL" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips PR carrying needs-session hold label"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$OLD_SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips stale workflow_run head"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock proceeds on failing PR Require Checks"
assert_has "$res" "pr-number=21065" "unblock emits pr-number=21065"

POLICY_JSON="$(
  write_json dependabot-policy.json <<'EOF'
{
  "schemaVersion": 2,
  "fastTrack": { "npm": ["@anthropic-ai/claude-code"], "github-actions": ["anthropics/*"], "own": ["melodic-software/*"] },
  "autoMerge": {
    "ecosystems": ["github-actions", "npm", "pip", "uv", "nuget"],
    "publishers": { "actions/*": { "tier": "auto" }, "github/*": { "tier": "auto" }, "anthropics/*": { "tier": "auto" } },
    "reviewOnly": [
      { "repository": "melodic-software/claude-code-plugins", "ecosystem": "npm", "directory": "/plugins/sql-server", "dependency": "tedious" }
    ],
    "excludeSemverMajor": true
  }
}
EOF
)"
if [[ -f "$REPO_ROOT/automation.json" ]]; then
  AUTOMATION_CFG="$REPO_ROOT/automation.json"
else
  AUTOMATION_CFG="$(write_json automation.json <<<'{}')"
fi
CHECKS_RUN_PASS="$(jq '.path = ".github/workflows/pr-require-checks.yml" | .conclusion = "success" | .event = "pull_request"' "$FIX_DIR/workflow-run-47405314875.json" | write_json checks-run-pass.json)"

PR_DEP_AUTO="$(jq '.user = {"login":"dependabot[bot]","id":49699333} | .title = "chore(deps): Bump mermaid from 12.4.0 to 12.4.1 in /lib/cdn-pins" | .body = "Updates `mermaid` from 12.4.0 to 12.4.1" | .head.ref = "dependabot/npm_and_yarn/lib/cdn-pins/mermaid-12.4.1" | .commits = 1 | .changed_files = 2' "$PR_VALID" | write_json pr-dep-auto.json)"
COMMITS_DEP_AUTO="$(jq -n --arg sha "$SHA" '[{"sha":$sha,"author":{"id":49699333,"login":"dependabot[bot]"},"committer":{"id":19864447},"commit":{"message":"chore(deps): Bump mermaid from 12.4.0 to 12.4.1\n\nBumps [mermaid](https://example.invalid/mermaid) from 12.4.0 to 12.4.1.\n\n---\nupdated-dependencies:\n- dependency-name: mermaid\n  dependency-version: 12.4.1\n  update-type: version-update:semver-patch\n...","verification":{"verified":true,"reason":"valid"}}}]' | write_json commits-dep-auto.json)"
FILES_DEP_AUTO="$(write_json files-dep-auto.json <<<'[{"filename":"lib/cdn-pins/package.json"},{"filename":"lib/cdn-pins/package-lock.json"}]')"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DEP_AUTO" MOCK_RUN_FILE="$CHECKS_RUN_PASS" MOCK_PR_COMMITS_FILE="$COMMITS_DEP_AUTO" MOCK_PR_FILES_FILE="$FILES_DEP_AUTO" STANDARDS_POLICY_FILE="$POLICY_JSON" AUTOMATION_CONFIG_FILE="$AUTOMATION_CFG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge proceeds on PR Require Checks for verified Dependabot auto-tier PR"
assert_has "$res" "pipeline-outcome=pass" "merge marks verified Dependabot auto-tier PR pass"
assert_has "$res" "verify-hold=false" "merge clears verify-hold for verified Dependabot auto-tier PR"

FILES_DEP_PROTECTED="$(write_json files-dep-protected.json <<<'[{"filename":".github/requirements-relock.txt"},{"filename":"lib/cdn-pins/package.json"}]')"
RUNS_DEP_PASS="$(jq '.workflow_runs = [(.workflow_runs[0] | .id = 47405314876 | .event = "pull_request" | .conclusion = "skipped"), (.workflow_runs[0] | .event = "pull_request_target" | .conclusion = "success")]' "$FIX_DIR/workflow-runs-21065.json" | write_json runs-dep-pass.json)"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DEP_AUTO" MOCK_RUN_FILE="$CHECKS_RUN_PASS" MOCK_PR_COMMITS_FILE="$COMMITS_DEP_AUTO" MOCK_PR_FILES_FILE="$FILES_DEP_PROTECTED" MOCK_RUNS_FILE="$RUNS_EMPTY" STANDARDS_POLICY_FILE="$POLICY_JSON" AUTOMATION_CONFIG_FILE="$AUTOMATION_CFG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge skips PR Require Checks for review-tier Dependabot PR without passing Review Pull Request run"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DEP_AUTO" MOCK_RUN_FILE="$CHECKS_RUN_PASS" MOCK_PR_COMMITS_FILE="$COMMITS_DEP_AUTO" MOCK_PR_FILES_FILE="$FILES_DEP_PROTECTED" MOCK_RUNS_FILE="$RUNS_DEP_PASS" MOCK_JOBS_FILE="$JOBS_REVIEWED" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" STANDARDS_POLICY_FILE="$POLICY_JSON" AUTOMATION_CONFIG_FILE="$AUTOMATION_CFG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge proceeds on PR Require Checks for review-tier Dependabot PR with existing passing Review Pull Request run"
assert_has "$res" "base-ref=main" "merge proceeds on PR Require Checks for review-tier Dependabot PR with existing passing Review Pull Request run emits the base branch"
assert_has "$res" "pipeline-outcome=pass" "merge emits pass for review-tier Dependabot PR with verified Review Pull Request pass"
assert_has "$res" "verify-hold=false" "merge clears verify-hold for review-tier Dependabot PR with verified Review Pull Request pass"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DEP_AUTO" MOCK_RUN_FILE="$CHECKS_RUN_PASS" MOCK_PR_COMMITS_FILE="$COMMITS_DEP_AUTO" MOCK_PR_FILES_FILE="$FILES_DEP_PROTECTED" MOCK_RUNS_FILE="$RUNS_DEP_PASS" MOCK_JOBS_FILE="$JOBS_REVIEWED" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_BASE" STANDARDS_POLICY_FILE="$POLICY_JSON" AUTOMATION_CONFIG_FILE="$AUTOMATION_CFG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge skips PR Require Checks for review-tier Dependabot PR whose review names no base branch"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DEP_AUTO" MOCK_RUN_FILE="$CHECKS_RUN_PASS" MOCK_PR_COMMITS_FILE="$COMMITS_DEP_AUTO" MOCK_PR_FILES_FILE="$FILES_DEP_PROTECTED" MOCK_RUNS_FILE="$RUNS_DEP_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_HOLD" STANDARDS_POLICY_FILE="$POLICY_JSON" AUTOMATION_CONFIG_FILE="$AUTOMATION_CFG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge skips PR Require Checks for review-tier Dependabot PR when Review Pull Request verdict is hold"

review_tier() {
  local event="$1" jobs="$2" config="$3"
  shift 3
  local -a trigger=(EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)
  case "$event" in
    checks) trigger+=(MOCK_RUN_FILE="$CHECKS_RUN_PASS" WR_RUN_PATH=.github/workflows/pr-require-checks.yml) ;;
    review) trigger+=(MOCK_RUN_FILE="$RUN_PASS" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml) ;;
    *) trigger=(EVENT_NAME="$event" INPUT_PR=21065) ;;
  esac
  run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DEP_AUTO" MOCK_PR_COMMITS_FILE="$COMMITS_DEP_AUTO" MOCK_PR_FILES_FILE="$FILES_DEP_PROTECTED" \
    MOCK_RUNS_FILE="$RUNS_DEP_PASS" MOCK_JOBS_FILE="$jobs" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
    STANDARDS_POLICY_FILE="$POLICY_JSON" AUTOMATION_CONFIG_FILE="$config" "${trigger[@]}" "$@"
}

CFG_REVIEWS_ON="$(write_json cfg-reviews-on.json <<<'{"stages":{"code-review":{"enabled":true},"security-review":{"enabled":true}}}')"
FILES_DEP_LIKE_REASON="$(write_json files-dep-like-reason.json <<<'[{"filename":"docs/a,policy-unreadable:b,commits-unavailable"}]')"
CFG_SECURITY_OFF="$(write_json cfg-security-off.json <<<'{"stages":{"security-review":{"enabled":false}},"execution":{"stages":{"security-review":{"enabled":true}}}}')"
CFG_SECURITY_MODE_OFF="$(write_json cfg-security-mode-off.json <<<'{"stages":{"security-review":{"mode":"off"}}}')"
CFG_SECURITY_EXECUTION_OFF="$(write_json cfg-security-execution-off.json <<<'{"execution":{"stages":{"security-review":{"enabled":false}}}}')"
CFG_SECURITY_BACK_ON="$(write_json cfg-security-back-on.json <<<'{"stages":{"security-review":{"enabled":true}},"execution":{"stages":{"security-review":{"enabled":false}}}}')"

for event in checks pull_request_target; do
  for jobs in "$JOBS_NO_REVIEW" "$JOBS_CODE_ONLY" "$JOBS_SECURITY_ONLY" "$JOBS_CANCELLED"; do
    res="$(review_tier "$event" "$jobs" "$CFG_REVIEWS_ON")"
    assert_only "$res" "proceed=false" "review-tier Dependabot PR waits on $event until both reviews ran (${jobs##*/})"
  done
done
for event in review workflow_dispatch; do
  for jobs in "$JOBS_NO_REVIEW" "$JOBS_CODE_ONLY" "$JOBS_SECURITY_ONLY" "$JOBS_CANCELLED"; do
    res="$(review_tier "$event" "$jobs" "$CFG_REVIEWS_ON")"
    assert_has "$res" "pipeline-outcome=hold" "review-tier Dependabot PR is on hold on $event until both reviews ran (${jobs##*/})"
    assert_has "$res" "verify-hold=true" "review-tier Dependabot PR sets verify-hold on $event until both reviews ran (${jobs##*/})"
  done
  rm -f "$TMP_ROOT/jobs-read"
  res="$(review_tier "$event" "$JOBS_REVIEWED" "$CFG_REVIEWS_ON" MOCK_JOBS_ONCE="$TMP_ROOT/jobs-read")"
  assert_only "$res" "proceed=false" "an unreadable job list only skips on $event"
  res="$(review_tier "$event" "$JOBS_NO_REVIEW" "$CFG_REVIEWS_ON" STANDARDS_POLICY_FILE= MOCK_PR_FILES_FILE="$FILES_DEP_AUTO")"
  assert_only "$res" "proceed=false" "an unreadable Dependabot policy only skips on $event"
  res="$(review_tier "$event" "$JOBS_NO_REVIEW" "$CFG_REVIEWS_ON" STANDARDS_POLICY_FILE=)"
  assert_has "$res" "pipeline-outcome=hold" "a protected path holds on $event while the Dependabot policy is unreadable"
  res="$(review_tier "$event" "$JOBS_NO_REVIEW" "$CFG_REVIEWS_ON" MOCK_PR_FILES_FILE="$FILES_DEP_LIKE_REASON")"
  assert_has "$res" "pipeline-outcome=hold" "a file name that looks like a policy reason holds on $event"
done
for event in checks pull_request_target review workflow_dispatch; do
  for jobs in "$JOBS_REVIEWED" "$JOBS_FALLBACK"; do
    res="$(review_tier "$event" "$jobs" "$CFG_REVIEWS_ON")"
    assert_has "$res" "pipeline-outcome=pass" "review-tier Dependabot PR passes on $event when both reviews ran (${jobs##*/})"
  done
  res="$(review_tier "$event" "$JOBS_NO_REVIEW" "$CFG_REVIEWS_ON" ANTHROPIC_PROVIDER_DISABLED=true)"
  assert_has "$res" "pipeline-outcome=pass" "review-tier Dependabot PR keeps its verdict on $event while the provider is switched off"
  res="$(review_tier "$event" "$JOBS_CODE_ONLY" "$CFG_REVIEWS_ON" SECURITY_REVIEW_DISABLED=true)"
  assert_has "$res" "pipeline-outcome=pass" "review-tier Dependabot PR keeps its verdict on $event while the security review is switched off"
  res="$(review_tier "$event" "$JOBS_SECURITY_ONLY" "$CFG_REVIEWS_ON" PR_REVIEW_DISABLED=true)"
  assert_has "$res" "pipeline-outcome=pass" "review-tier Dependabot PR keeps its verdict on $event while the code review is switched off"
done
for config in "$CFG_SECURITY_OFF" "$CFG_SECURITY_MODE_OFF" "$CFG_SECURITY_EXECUTION_OFF"; do
  res="$(review_tier checks "$JOBS_CODE_ONLY" "$config")"
  assert_has "$res" "pipeline-outcome=pass" "a review whose stage is off is not required (${config##*/})"
done
for config in "$CFG_SECURITY_BACK_ON" "$TMP_ROOT/no-such-config.json"; do
  res="$(review_tier checks "$JOBS_CODE_ONLY" "$config")"
  assert_only "$res" "proceed=false" "a review whose stage is on or unreadable is required (${config##*/})"
done
res="$(review_tier checks "$JOBS_CODE_ONLY" "$CFG_REVIEWS_ON" PR_REVIEW_DISABLED=true)"
assert_only "$res" "proceed=false" "switching off one review does not excuse the other"

res="$(review_tier review "$JOBS_NO_REVIEW" "$CFG_REVIEWS_ON" MOCK_PR_FILES_FILE="$FILES_DEP_AUTO")"
assert_has "$res" "pipeline-outcome=pass" "auto-tier Dependabot PR follows the policy after its Review Pull Request run"

PR_DEP_REVIEW_ONLY="$(jq '.user = {"login":"dependabot[bot]","id":49699333} | .title = "chore(deps): Bump tedious from 18.0.0 to 18.0.1 in /plugins/sql-server" | .body = "" | .head.ref = "dependabot/npm_and_yarn/plugins/sql-server/tedious-18.0.1" | .commits = 1 | .changed_files = 1' "$PR_VALID" | write_json pr-dep-review-only.json)"
COMMITS_DEP_REVIEW_ONLY="$(jq -n --arg sha "$SHA" '[{"sha":$sha,"author":{"id":49699333,"login":"dependabot[bot]"},"committer":{"id":19864447},"commit":{"message":"chore(deps): Bump tedious from 18.0.0 to 18.0.1\n\nBumps [tedious](https://example.invalid/tedious) from 18.0.0 to 18.0.1.\n\n---\nupdated-dependencies:\n- dependency-name: tedious\n  dependency-version: 18.0.1\n  update-type: version-update:semver-patch\n...","verification":{"verified":true,"reason":"valid"}}}]' | write_json commits-dep-review-only.json)"
FILES_DEP_REVIEW_ONLY="$(write_json files-dep-review-only.json <<<'[{"filename":"plugins/sql-server/package-lock.json"}]')"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DEP_REVIEW_ONLY" MOCK_RUN_FILE="$CHECKS_RUN_PASS" MOCK_PR_COMMITS_FILE="$COMMITS_DEP_REVIEW_ONLY" MOCK_PR_FILES_FILE="$FILES_DEP_REVIEW_ONLY" MOCK_RUNS_FILE="$RUNS_EMPTY" STANDARDS_POLICY_FILE="$POLICY_JSON" AUTOMATION_CONFIG_FILE="$AUTOMATION_CFG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge skips PR Require Checks for reviewOnly Dependabot package"

PR_DEP_MAJOR="$(jq '.title = "chore(deps): Bump mermaid from 12.4.0 to 13.0.0 in /lib/cdn-pins" | .body = "Updates `mermaid` from 12.4.0 to 13.0.0"' "$PR_DEP_AUTO" | write_json pr-dep-major.json)"
COMMITS_DEP_MAJOR="$(jq -n --arg sha "$SHA" '[{"sha":$sha,"author":{"id":49699333,"login":"dependabot[bot]"},"committer":{"id":19864447},"commit":{"message":"chore(deps): Bump mermaid from 12.4.0 to 13.0.0\n\nBumps [mermaid](https://example.invalid/mermaid) from 12.4.0 to 13.0.0.\n\n---\nupdated-dependencies:\n- dependency-name: mermaid\n  dependency-version: 13.0.0\n  update-type: version-update:semver-major\n...","verification":{"verified":true,"reason":"valid"}}}]' | write_json commits-dep-major.json)"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DEP_MAJOR" MOCK_RUN_FILE="$CHECKS_RUN_PASS" MOCK_PR_COMMITS_FILE="$COMMITS_DEP_MAJOR" MOCK_PR_FILES_FILE="$FILES_DEP_AUTO" MOCK_RUNS_FILE="$RUNS_EMPTY" STANDARDS_POLICY_FILE="$POLICY_JSON" AUTOMATION_CONFIG_FILE="$AUTOMATION_CFG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge skips PR Require Checks for major Dependabot bump"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$CHECKS_RUN_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge skips PR Require Checks for non-Dependabot PR"

GQL_DEP_SAFE="$(jq '.data.repository.pullRequest.author = {"__typename":"Bot","login":"dependabot","databaseId":49699333} | .data.repository.pullRequest.authorAssociation = "NONE" | .data.repository.pullRequest.files.nodes = [{"path":"lib/cdn-pins/package.json"}]' "$GQL_CLEAN_PASS" | write_json gql-dep-safe.json)"
GQL_DEP_GH_REQ="$(jq '.data.repository.pullRequest.files.nodes = [{"path":".github/requirements-relock.txt"}]' "$GQL_DEP_SAFE" | write_json gql-dep-gh-req.json)"
GQL_DEP_MIXED_CASE="$(jq '.data.repository.pullRequest.files.nodes = [{"path":".GitHub/workflows/ci.yml"}]' "$GQL_DEP_SAFE" | write_json gql-dep-mixed-case.json)"
GQL_DEP_SPOOF="$(jq '.data.repository.pullRequest.author.databaseId = 99999' "$GQL_DEP_SAFE" | write_json gql-dep-spoof.json)"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_DEP_SAFE" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock admits dependabot[bot] PR when protected_files == 0"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_DEP_GH_REQ" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock blocks dependabot[bot] PR touching .github/requirements-relock.txt"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_DEP_MIXED_CASE" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock blocks dependabot[bot] PR touching mixed-case .GitHub/workflows/ci.yml"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_DEP_SPOOF" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock rejects spoofed dependabot Bot with wrong databaseId"

PRC_RUN_ID="99112233"
PRC_RUNS_FAILED_ATT1="$(jq --argjson id "$PRC_RUN_ID" \
  '.workflow_runs[0] |= (.id = $id | .name = "PR Require Checks" | .path = ".github/workflows/pr-require-checks.yml" | .event = "pull_request" | .status = "completed" | .conclusion = "failure" | .run_attempt = 1)' \
  "$FIX_DIR/workflow-runs-21065.json" | write_json prc-runs-fail-1.json)"
PRC_RUNS_FAILED_ATT3="$(jq '.workflow_runs[0].run_attempt = 3' "$PRC_RUNS_FAILED_ATT1" | write_json prc-runs-fail-3.json)"
PRC_RUN_FAILED_ATT1="$(jq '.workflow_runs[0]' "$PRC_RUNS_FAILED_ATT1" | write_json prc-run-fail-1.json)"
PRC_JOBS_ONLY_CI="$(jq '.jobs[0].name = "Test Node" | .jobs[0].conclusion = "success" | .jobs[1].name = "CI Status" | .jobs[1].conclusion = "failure"' \
  "$FIX_DIR/jobs-47405314875.json" | write_json prc-jobs-only-ci.json)"
PRC_JOBS_OTHER_FAIL="$(jq '.jobs[0].conclusion = "failure"' "$PRC_JOBS_ONLY_CI" | write_json prc-jobs-other-fail.json)"
PRC_JOBS_UNPARSABLE="$(printf '%s<html>\n' "$(<"$PRC_JOBS_ONLY_CI")" | write_json prc-jobs-unparsable.json)"
RUNS_IN_PROGRESS="$(jq '.workflow_runs[0].status = "in_progress" | .workflow_runs[0].conclusion = null' "$FIX_DIR/workflow-runs-21065.json" | write_json runs-in-progress.json)"

RERUN_LOG="$TMP_ROOT/reruns.log"
: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_FAILED_ATT1" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge still proceeds after triggering CI Status rerun"
assert_has "$res" "pipeline-outcome=pass" "merge keeps the passing verdict after triggering CI Status rerun"
if grep -qF "POST repos/$REPO/actions/runs/$PRC_RUN_ID/rerun-failed-jobs" "$RERUN_LOG"; then
  ok "merge triggers rerun-failed-jobs when PR Require Checks failed only on CI Status"
else
  fail "expected rerun-failed-jobs call for CI Status-only failure, got: $(cat "$RERUN_LOG")"
fi

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_FAILED_ATT1" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_OTHER_FAIL" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge proceeds when a non-CI-Status job makes the CI Status rerun ineligible"
assert_has "$res" "pipeline-outcome=pass" "merge keeps the passing verdict when the CI Status rerun is ineligible"
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "merge does not trigger rerun-failed-jobs when a non-CI-Status job also failed"
else
  fail "unexpected rerun-failed-jobs when another job failed: $(cat "$RERUN_LOG")"
fi

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_FAILED_ATT1" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" MOCK_RERUN_FAIL=1 \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge proceeds when the CI Status rerun request fails"
assert_has "$res" "pipeline-outcome=pass" "merge keeps the passing verdict when the CI Status rerun request fails"
assert_has "$(cat "$RERUN_LOG")" "POST repos/$REPO/actions/runs/$PRC_RUN_ID/rerun-failed-jobs" "merge attempted the CI Status rerun that failed"

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_FAILED_ATT1" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_UNPARSABLE" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success 2>/dev/null)"
assert_has "$res" "proceed=true" "merge proceeds when the PR Require Checks job list is unparsable"
assert_has "$res" "pipeline-outcome=pass" "merge keeps the passing verdict when the PR Require Checks job list is unparsable"
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "merge does not trigger rerun-failed-jobs when the PR Require Checks job list is unparsable"
else
  fail "unexpected rerun-failed-jobs on an unparsable job list: $(cat "$RERUN_LOG")"
fi

: >"$RERUN_LOG"
run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUNS_FILE="$PRC_RUNS_FAILED_ATT3" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success >/dev/null
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "merge caps rerun-failed-jobs below run_attempt 3"
else
  fail "unexpected rerun-failed-jobs at attempt 3: $(cat "$RERUN_LOG")"
fi

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$PRC_RUN_FAILED_ATT1" MOCK_RUNS_FILE="$RUNS_DISPATCH" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=failure)"
assert_only "$res" "proceed=false" "failed PR Require Checks reconciliation never invokes merge directly"
if grep -qF "POST repos/$REPO/actions/runs/$PRC_RUN_ID/rerun-failed-jobs" "$RERUN_LOG"; then
  ok "failed PR Require Checks after Review Pull Request pass triggers rerun-failed-jobs (closes completion-order race)"
else
  fail "expected rerun-failed-jobs when PR Require Checks completes after Review Pull Request pass, got: $(cat "$RERUN_LOG")"
fi

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$PRC_RUN_FAILED_ATT1" MOCK_RUNS_FILE="$RUNS_DISPATCH" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_BASE" \
  MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=failure)"
if grep -qF "rerun-failed-jobs" "$RERUN_LOG"; then
  fail "unexpected rerun-failed-jobs when the review names no base branch: $(cat "$RERUN_LOG")"
else
  ok "failed PR Require Checks does not rerun CI Status when the review names no base branch"
fi

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$PRC_RUN_FAILED_ATT1" MOCK_RUNS_FILE="$RUNS_DISPATCH" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_OTHER_FAIL" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=failure)"
assert_only "$res" "proceed=false" "failed PR Require Checks skips merge when a non-CI-Status job makes the rerun ineligible"
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "failed PR Require Checks does not rerun when a non-CI-Status job also failed"
else
  fail "unexpected rerun-failed-jobs when another job failed: $(cat "$RERUN_LOG")"
fi

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$PRC_RUN_FAILED_ATT1" MOCK_RUNS_FILE="$RUNS_DISPATCH" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" MOCK_RERUN_FAIL=1 \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=failure)"
assert_only "$res" "proceed=false" "failed PR Require Checks skips merge when the CI Status rerun request fails"
assert_has "$(cat "$RERUN_LOG")" "POST repos/$REPO/actions/runs/$PRC_RUN_ID/rerun-failed-jobs" "failed PR Require Checks attempted the CI Status rerun that failed"

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$PRC_RUN_FAILED_ATT1" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=failure)"
assert_has "$res" "proceed=false" "failed PR Require Checks without passing pipeline skips merge"
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "failed PR Require Checks does not rerun when Review Pull Request has not passed"
else
  fail "unexpected rerun-failed-jobs without passing pipeline: $(cat "$RERUN_LOG")"
fi

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RUNS_FILE="$RUNS_IN_PROGRESS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips CI Status-only failure while Review Pull Request is still in progress"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_JOBS_FILE="$PRC_JOBS_OTHER_FAIL" MOCK_RUNS_FILE="$RUNS_IN_PROGRESS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock proceeds when a non-CI-Status job failed even while Review Pull Request is in progress"

RUN_SIGNAL_PASS="$(jq '.path = ".github/workflows/on-review-signal.yml" | .event = "pull_request_review" | .conclusion = "success"' "$FIX_DIR/workflow-run-47405314875.json" | write_json run-signal-pass.json)"
RUN_SIGNAL_TAMPERED="$(jq '.path = ".github/workflows/other.yml"' "$RUN_SIGNAL_PASS" | write_json run-signal-tampered.json)"
RUN_SIGNAL_UNTRUSTED_ACTOR="$(jq '.triggering_actor.id = 9999001 | .actor.id = 9999001' "$RUN_SIGNAL_PASS" | write_json run-signal-untrusted-actor.json)"
RUN_SIGNAL_OLD_SHA="$(jq --arg sha "$OLD_SHA" '.head_sha = $sha' "$RUN_SIGNAL_PASS" | write_json run-signal-old-sha.json)"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_UNRESOLVED" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock proceeds on On Review Signal when trusted reviewer-id bot leaves unresolved thread"
assert_has "$res" "pr-number=21065" "On Review Signal emits pr-number=21065"
assert_has "$res" "trigger-event=pull_request_review" "On Review Signal emits trigger-event=pull_request_review"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_PAGE1_PAGINATED" MOCK_GQL_PAGE2_FILE="$GQL_PAGE2_UNRESOLVED" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "On Review Signal paginates reviewThreads past page 1 to find trusted unresolved thread"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_UNRESOLVED" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_IN_PROGRESS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "On Review Signal skips while Review Pull Request is still in progress to coalesce findings"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CHANGES_REQUESTED" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "On Review Signal proceeds on trusted body-only changes_requested review even when inline threads are 0"
assert_has "$res" "trigger-event=pull_request_review" "body-only changes_requested emits trigger-event=pull_request_review"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CHANGES_REQUESTED" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "Review Pull Request pass completion preserves coalesced body-only changes_requested review"
assert_has "$res" "trigger-event=workflow_run" "Review Pull Request completion emits trigger-event=workflow_run"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CHANGES_REQUESTED_EMPTY" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "On Review Signal skips changes_requested with empty body and zero unresolved threads"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CHANGES_REQUESTED_STALE" MOCK_RUN_FILE="$RUN_PASS" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "Review Pull Request pass completion ignores stale-commit changes_requested review"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "On Review Signal skips when zero actionable trusted threads or reviews exist"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_UNTRUSTED_THREAD" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "On Review Signal ignores unresolved thread from untrusted numeric actor id"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CHANGES_REQUESTED_UNTRUSTED" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "On Review Signal ignores changes_requested from untrusted numeric actor id"

res="$(run_resolve resolve-unblock.sh env TRUSTED_ACTORS_FILE="$TMP_ROOT/missing.json" MOCK_GQL_FILE="$GQL_UNRESOLVED" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock fails closed when TRUSTED_ACTORS_FILE is missing"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_UNRESOLVED" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "On Review Signal skips non-pull_request_review event"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_UNRESOLVED" MOCK_RUN_FILE="$RUN_SIGNAL_TAMPERED" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "On Review Signal skips when upstream API verification fails"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_UNRESOLVED" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "On Review Signal skips when WR_RUN_ID is missing"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_UNRESOLVED" MOCK_RUN_FILE="$RUN_SIGNAL_UNTRUSTED_ACTOR" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "On Review Signal skips when triggering_actor.id is not in trusted feedback ids"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_UNRESOLVED" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO=fork/claude-code-plugins WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "On Review Signal skips fork PR"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_UNRESOLVED" MOCK_RUN_FILE="$RUN_SIGNAL_OLD_SHA" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$OLD_SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "On Review Signal skips stale head SHA"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_HOLD_LABEL" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "On Review Signal skips PR carrying hold label"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_NEEDS_SESSION_UPPER_LABEL" MOCK_RUN_FILE="$RUN_SIGNAL_PASS" MOCK_RUNS_FILE="$RUNS_EMPTY" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-review-signal.yml WR_EVENT=pull_request_review WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "On Review Signal skips PR carrying case-insensitive needs-session hold label"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DEP_AUTO" MOCK_PR_COMMITS_FILE="$COMMITS_DEP_AUTO" MOCK_PR_FILES_FILE="$FILES_DEP_AUTO" STANDARDS_POLICY_FILE="$POLICY_JSON" AUTOMATION_CONFIG_FILE="$AUTOMATION_CFG" \
  EVENT_NAME=pull_request_target INPUT_PR=21065)"
assert_has "$res" "proceed=true" "merge pull_request_target proceeds for verified dependabot[bot] auto-tier PR"
assert_has "$res" "base-ref=main" "merge pull_request_target proceeds for verified dependabot[bot] auto-tier PR emits the base branch"
assert_has "$res" "pipeline-outcome=pass" "merge pull_request_target sets pass for dependabot[bot] auto-tier PR"
assert_has "$res" "verify-hold=false" "merge pull_request_target clears verify-hold for dependabot[bot] auto-tier PR"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DEP_AUTO" MOCK_PR_COMMITS_FILE="$COMMITS_DEP_AUTO" MOCK_PR_FILES_FILE="$FILES_DEP_PROTECTED" MOCK_RUNS_FILE="$RUNS_EMPTY" STANDARDS_POLICY_FILE="$POLICY_JSON" AUTOMATION_CONFIG_FILE="$AUTOMATION_CFG" \
  EVENT_NAME=pull_request_target INPUT_PR=21065)"
assert_has "$res" "proceed=false" "merge pull_request_target skips review-tier dependabot[bot] PR without passing Review Pull Request run"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DEP_AUTO" MOCK_PR_COMMITS_FILE="$COMMITS_DEP_AUTO" MOCK_PR_FILES_FILE="$FILES_DEP_PROTECTED" MOCK_RUNS_FILE="$RUNS_DEP_PASS" MOCK_JOBS_FILE="$JOBS_REVIEWED" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" STANDARDS_POLICY_FILE="$POLICY_JSON" AUTOMATION_CONFIG_FILE="$AUTOMATION_CFG" \
  EVENT_NAME=pull_request_target INPUT_PR=21065)"
assert_has "$res" "proceed=true" "merge pull_request_target proceeds for review-tier dependabot[bot] PR with passing Review Pull Request verdict"
assert_has "$res" "base-ref=main" "merge pull_request_target proceeds for review-tier dependabot[bot] PR with passing Review Pull Request verdict emits the base branch"
assert_has "$res" "pipeline-outcome=pass" "merge pull_request_target sets pass for review-tier dependabot[bot] PR with passing verdict"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DEP_AUTO" MOCK_PR_COMMITS_FILE="$COMMITS_DEP_AUTO" MOCK_PR_FILES_FILE="$FILES_DEP_PROTECTED" MOCK_RUNS_FILE="$RUNS_DEP_PASS" MOCK_JOBS_FILE="$JOBS_REVIEWED" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_BASE" STANDARDS_POLICY_FILE="$POLICY_JSON" AUTOMATION_CONFIG_FILE="$AUTOMATION_CFG" \
  EVENT_NAME=pull_request_target INPUT_PR=21065)"
assert_has "$res" "proceed=false" "merge pull_request_target skips review-tier dependabot[bot] PR whose review names no base branch"

PR_RELEASE_BOT="$(jq '.user = {"login":"melodic-release[bot]","id":337859524} | .head.ref = "release/plugins" | .commits = 1 | .changed_files = 3' "$PR_VALID" | write_json pr-release-bot.json)"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_RELEASE_BOT" \
  EVENT_NAME=pull_request_target INPUT_PR=21065)"
assert_has "$res" "proceed=false" "merge pull_request_target skips melodic-release[bot] release PR (sole queue authority is release-publish-plugins.yml)"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_RELEASE_BOT" MOCK_RUN_FILE="$RUN_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge workflow_run skips self-merging app PR listed in adoption.self-merging-apps"

BLOCK_PIPELINE_YAML="$TMP_ROOT/block-pipeline.yaml"
cat <<'EOF' >"$BLOCK_PIPELINE_YAML"
adoption:
  self-merging-apps:
    - 337859524 # release bot
EOF
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_RELEASE_BOT" MOCK_RUN_FILE="$RUN_PASS" PIPELINE_CONFIG_FILE="$BLOCK_PIPELINE_YAML" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge workflow_run skips self-merging app PR configured via YAML block sequence"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DEP_AUTO" MOCK_PR_COMMITS_FILE="$COMMITS_DEP_AUTO" MOCK_PR_FILES_FILE="$FILES_DEP_AUTO" MOCK_RUNS_FILE="$RUNS_EMPTY" STANDARDS_POLICY_FILE="$POLICY_JSON" \
  EVENT_NAME=pull_request_target INPUT_PR=21065)"
assert_has "$res" "proceed=false" "merge pull_request_target fails closed when automation config env vars are both unset and default config is absent"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" EVENT_NAME=pull_request_target INPUT_PR=21065)"
assert_has "$res" "proceed=false" "merge pull_request_target rejects non-bot human PR"

merge_job_shape="$(
  node --input-type=module - "$REPO_ROOT/.github/scripts/lib/workflow-text.mjs" "$REPO_ROOT/.github/workflows/on-pull-request-merge.yml" <<'EOF'
const [lib, workflow] = process.argv.slice(2);
const { readFileSync } = await import("node:fs");
const { workflowText, expandOptionsJson } = await import(lib);
const wf = workflowText(readFileSync(workflow, "utf8"));
const job = wf.job("merge-pull-request");
const options = expandOptionsJson({ "options-json": /^ {6}options-json: (.*)$/m.exec(job)?.[1] ?? "" });
delete options["options-json"];
const lines = Object.entries(options).map(([key, value]) => `option ${key}=${value}`);
lines.push(`top-level base-ref=${/^ {6}base-ref:/m.test(job) ? "present" : "absent"}`);
lines.push(`resolve-merge output base-ref=${wf.outputs("resolve-merge")["base-ref"] ?? ""}`);
process.stdout.write(`${lines.join("\n")}\n`);
EOF
)"
assert_has "$merge_job_shape" "option base-ref=\${{ needs.resolve-merge.outputs['base-ref'] }}" "merge job passes the base branch resolve-merge read inside options-json"
assert_has "$merge_job_shape" "option verify-hold=\${{ needs.resolve-merge.outputs['verify-hold'] }}" "merge job passes resolve-merge's verify-hold inside options-json"
assert_has "$merge_job_shape" "option is-fork=\${{ needs.resolve-merge.outputs['is-fork'] }}" "merge job passes resolve-merge's is-fork inside options-json"
assert_has "$merge_job_shape" "option is-draft=\${{ needs.resolve-merge.outputs['is-draft'] }}" "merge job passes resolve-merge's is-draft inside options-json"
assert_has "$merge_job_shape" "option broker-url=\${{ vars.LANES_BROKER_URL }}" "merge job passes the lanes broker URL inside options-json"
assert_has "$merge_job_shape" "option broker-audience=\${{ vars.LANES_BROKER_AUDIENCE }}" "merge job passes the lanes broker audience inside options-json"
assert_has "$merge_job_shape" "top-level base-ref=absent" "merge job passes no top-level base-ref input outside the reusable workflow's runner contract"
assert_has "$merge_job_shape" "resolve-merge output base-ref=\${{ steps.resolve.outputs['base-ref'] }}" "resolve-merge job exposes the base branch its resolver step emits"

MQ_STUB="$TMP_ROOT/stub-classify.mjs"
cat <<'EOF' >"$MQ_STUB"
process.stdout.write(`${process.env.MOCK_MQ_OUTPUT}\n`);
EOF

MQ_BASE_SHA="1111111111111111111111111111111111111111"
MQ_BRANCH="gh-readonly-queue/main/pr-22430-$MQ_BASE_SHA"

MQ_OUT_UNBLOCK="$(jq -cn --arg sha "$SHA" --arg base "$MQ_BASE_SHA" '{
  decision: {
    kind: "unblock",
    prNumber: 22430,
    headBranch: "feat/sample",
    headSha: $sha,
    failedRunId: 50079927212,
    failedHeadSha: $sha,
    mergeGroupBaseSha: $base,
    removalReason: "failed_checks",
    failingCheckNames: ["Test Node"],
    staleBaseSync: "merge",
    conflictAction: "escalate",
    triggerEvent: "merge_group"
  },
  optionsJson: ({"failed-run-id":"50079927212","failed-head-sha":$sha,"trigger-event":"merge_group","merge-group-base-sha":$base,"stale-base-sync":"merge","conflict-action":"escalate"} | tojson)
}')"
res="$(run_resolve resolve-unblock.sh env MERGE_QUEUE_CLASSIFY_CLI="$MQ_STUB" MOCK_MQ_OUTPUT="$MQ_OUT_UNBLOCK" \
  BROKER_URL=https://broker.example/token BROKER_AUDIENCE=lanes-broker TRACEPARENT=00-trace-1 \
  EVENT_NAME=workflow_run WR_RUN_ID=50079927212 WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=merge_group WR_CONCLUSION=failure WR_HEAD_BRANCH="$MQ_BRANCH" WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA")"
assert_has "$res" "proceed=true" "unblock merge_group proceeds on unblock classification"
assert_has "$res" "decision=unblock" "unblock merge_group emits decision=unblock"
assert_has "$res" "pr-number=22430" "unblock merge_group emits pr-number=22430"
assert_has "$res" "trigger-event=merge_group" "unblock merge_group emits trigger-event=merge_group"
assert_has "$res" "options-json={\"role\":\"automations\",\"config-path\":\"automation.json\",\"broker-url\":\"https://broker.example/token\",\"broker-audience\":\"lanes-broker\",\"traceparent\":\"00-trace-1\",\"failed-run-id\":\"50079927212\",\"failed-head-sha\":\"$SHA\",\"trigger-event\":\"merge_group\",\"merge-group-base-sha\":\"$MQ_BASE_SHA\",\"stale-base-sync\":\"merge\",\"conflict-action\":\"escalate\"}" "unblock merge_group forwards merge_group metadata and policy knobs in options-json"

MQ_OUT_ESCALATE="$(jq -cn --arg sha "$SHA" '{
  decision: {
    kind: "escalate",
    prNumber: 22431,
    headBranch: "feat/protected",
    headSha: $sha,
    reason: "protected-files",
    protectedFiles: [".github/workflows/ci.yml"],
    failingCheckNames: ["Test Node"],
    removalReason: "failed_checks",
    detail: "touches protected file"
  },
  optionsJson: ""
}')"
res="$(run_resolve resolve-unblock.sh env MERGE_QUEUE_CLASSIFY_CLI="$MQ_STUB" MOCK_MQ_OUTPUT="$MQ_OUT_ESCALATE" \
  EVENT_NAME=workflow_run WR_RUN_ID=50079927212 WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=merge_group WR_CONCLUSION=failure WR_HEAD_BRANCH="$MQ_BRANCH" WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA")"
assert_has "$res" "proceed=false" "unblock merge_group does not invoke unblock-pull-request on escalate decision"
assert_has "$res" "decision=escalate" "unblock merge_group emits decision=escalate"
assert_has "$res" "pr-number=22431" "unblock merge_group emits escalated pr-number"

MQ_OUT_ROUTE="$(jq -cn --arg sha "$SHA" '{
  decision: {
    kind: "route-release-blocker",
    prNumber: 22430,
    headBranch: "release/plugins",
    headSha: $sha,
    failedRunId: 50079927212,
    failedHeadSha: $sha,
    removalReason: "failed_checks",
    failingCheckNames: ["Test Bash"],
    detail: "owned release branch ejected"
  },
  optionsJson: ""
}')"
res="$(run_resolve resolve-unblock.sh env MERGE_QUEUE_CLASSIFY_CLI="$MQ_STUB" MOCK_MQ_OUTPUT="$MQ_OUT_ROUTE" \
  EVENT_NAME=workflow_run WR_RUN_ID=50079927212 WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=merge_group WR_CONCLUSION=failure WR_HEAD_BRANCH="$MQ_BRANCH" WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA")"
assert_has "$res" "proceed=false" "unblock merge_group routes release/* away from unblock-pull-request"
assert_has "$res" "decision=route-release-blocker" "unblock merge_group emits decision=route-release-blocker"

MQ_OUT_IGNORE='{"decision":{"kind":"ignore","reason":"still-in-merge-queue","prNumber":22430,"detail":"still queued"},"optionsJson":""}'
res="$(run_resolve resolve-unblock.sh env MERGE_QUEUE_CLASSIFY_CLI="$MQ_STUB" MOCK_MQ_OUTPUT="$MQ_OUT_IGNORE" \
  EVENT_NAME=workflow_run WR_RUN_ID=50079927212 WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=merge_group WR_CONCLUSION=failure WR_HEAD_BRANCH="$MQ_BRANCH" WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA")"
assert_has "$res" "proceed=false" "unblock merge_group skips ignore decision"
assert_has "$res" "decision=ignore" "unblock merge_group emits decision=ignore"

res="$(run_resolve resolve-unblock.sh env \
  EVENT_NAME=workflow_run WR_RUN_ID=50079927212 WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=merge_group WR_CONCLUSION=success WR_HEAD_BRANCH="$MQ_BRANCH" WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA")"
assert_has "$res" "proceed=false" "unblock merge_group skips green conclusion before invoking classifier"

JOBS_NOOP_SKIPPED="$FIX_DIR/jobs-50309806716-noop.json"
JOBS_NOOP_FAILED_TRIGGER="$(jq '(.jobs[] | select(.name == "Resolve Review Trigger") | .conclusion) = "failure"' "$JOBS_NOOP_SKIPPED" | write_json jobs-noop-failed-trigger.json)"
JOBS_NOOP_MISSING_REVIEW="$(jq '.jobs |= map(select(.name != "Review Pull Request")) | .total_count = (.jobs | length)' "$JOBS_NOOP_SKIPPED" | write_json jobs-noop-missing-review.json)"
JOBS_NOOP_WITH_FAILED_VERDICT="$(jq '.jobs += [(.jobs[0] + {id: 155184999999, name: "Review Pull Request / Publish Pipeline Verdict", status: "completed", conclusion: "failure"})] | .total_count = (.jobs | length)' "$JOBS_NOOP_SKIPPED" | write_json jobs-noop-with-failed-verdict.json)"
RUN_PASS_TARGET="$(jq '.event = "pull_request_target"' "$RUN_PASS" | write_json run-pass-target.json)"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS_TARGET" MOCK_JOBS_FILE="$JOBS_NOOP_SKIPPED" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request_target WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips no-op on-pull-request-review twin where Review Pull Request was skipped"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_UNRESOLVED" MOCK_RUN_FILE="$RUN_PASS_TARGET" MOCK_JOBS_FILE="$JOBS_NOOP_SKIPPED" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request_target WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips no-op on-pull-request-review twin even when unrelated unresolved threads exist"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS_TARGET" MOCK_JOBS_FILE="$JOBS_NOOP_FAILED_TRIGGER" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request_target WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock proceeds when Resolve Review Trigger failed even if Review Pull Request was skipped"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS_TARGET" MOCK_JOBS_FILE="$JOBS_NOOP_MISSING_REVIEW" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request_target WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock fails closed when skipped Review Pull Request job is absent"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS_TARGET" MOCK_JOBS_FILE="$JOBS_NOOP_WITH_FAILED_VERDICT" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request_target WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock proceeds when Publish Pipeline Verdict failed alongside skipped Review Pull Request"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS_TARGET" MOCK_JOBS_FILE="$JOBS_NOOP_SKIPPED" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request_target WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_only "$res" "proceed=false" "resolve-merge skips no-op skipped review run without dequeuing or passing"

NOOP_RUN_ID="$((RUN_ID + 1))"
RUNS_PASS_BEHIND_NOOP="$(jq --argjson nid "$NOOP_RUN_ID" '.workflow_runs = [.workflow_runs[0], (.workflow_runs[0] | .id = $nid | .event = "pull_request")]' "$RUNS_DISPATCH" | write_json runs-pass-behind-noop.json)"
: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$PRC_RUN_FAILED_ATT1" MOCK_RUNS_FILE="$RUNS_PASS_BEHIND_NOOP" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_JOBS_NOOP_RUN_ID="$NOOP_RUN_ID" MOCK_JOBS_NOOP_FILE="$JOBS_NOOP_SKIPPED" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_VALID" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$PRC_RUN_ID" WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=failure)"
assert_only "$res" "proceed=false" "failed PR Require Checks with newer no-op twin still reconciles without invoking merge directly"
if grep -qF "POST repos/$REPO/actions/runs/$PRC_RUN_ID/rerun-failed-jobs" "$RERUN_LOG"; then
  ok "failed PR Require Checks skips newer no-op review twin and reruns CI Status for older passing review"
else
  fail "expected rerun-failed-jobs when passing review sits behind newer no-op twin, got: $(cat "$RERUN_LOG")"
fi

TELEMETRY_NO_WORKITEM_RAW="$FIX_DIR/telemetry-50628058903.jsonl"
CAPTURED_PR="$(jq -rs '.[1].dispatchMetadata.entityId' "$TELEMETRY_NO_WORKITEM_RAW")"
CAPTURED_RUN_ID="$(jq -rs '.[1].runRef.id' "$TELEMETRY_NO_WORKITEM_RAW")"
PR_CAPTURED="$(jq --argjson pr "$CAPTURED_PR" '.number = $pr' "$PR_VALID" | write_json pr-captured.json)"
RUN_CAPTURED="$(jq --argjson id "$CAPTURED_RUN_ID" --argjson pr "$CAPTURED_PR" '.id = $id | .pull_requests = [{"number": $pr}]' "$RUN_PASS" | write_json run-captured.json)"
RUNS_CAPTURED="$(jq --argjson id "$CAPTURED_RUN_ID" --argjson pr "$CAPTURED_PR" '.workflow_runs[0] |= (.id = $id | .pull_requests = [{"number": $pr}])' "$RUNS_DISPATCH" | write_json runs-captured.json)"
ARTIFACTS_CAPTURED="$(jq --arg name "automation-otel-review-${CAPTURED_PR}-${CAPTURED_RUN_ID}-1" --argjson id "$CAPTURED_RUN_ID" '
  (.artifacts[] | select(.name == "automation-otel-review-21065-47405314875-1")) |= (.name = $name | .workflow_run.id = $id)
' "$ARTIFACTS_VALID" | write_json artifacts-captured.json)"
GQL_CAPTURED="$(jq --argjson pr "$CAPTURED_PR" '.data.repository.pullRequest.number = $pr' "$GQL_CLEAN_PASS" | write_json gql-captured.json)"

ZIP_CAPTURED_NO_WORKITEM="$(make_telemetry_zip "$TELEMETRY_NO_WORKITEM_RAW" telemetry-captured-no-workitem.zip)"
TELEMETRY_NO_WORKITEM_WRONG_PR="$(jq -c 'if .schemaVersion == 1 then .dispatchMetadata.entityId = "99999" else . end' "$TELEMETRY_NO_WORKITEM_RAW" | write_json telemetry-no-workitem-wrong-pr.jsonl)"
TELEMETRY_NO_WORKITEM_WRONG_KIND="$(jq -c 'if .schemaVersion == 1 then .dispatchMetadata.entityKind = "issue" else . end' "$TELEMETRY_NO_WORKITEM_RAW" | write_json telemetry-no-workitem-wrong-kind.jsonl)"
TELEMETRY_NO_WORKITEM_NO_BASE="$(jq -c 'if .schemaVersion == 1 then del(.dispatchMetadata.baseRef) else . end' "$TELEMETRY_NO_WORKITEM_RAW" | write_json telemetry-no-workitem-no-base.jsonl)"
TELEMETRY_NO_WORKITEM_OTHER_BASE="$(jq -c 'if .schemaVersion == 1 then .dispatchMetadata.baseRef = "feat/parent" else . end' "$TELEMETRY_NO_WORKITEM_RAW" | write_json telemetry-no-workitem-other-base.jsonl)"
TELEMETRY_NO_WORKITEM_WRONG_REF="$(jq -c 'if .schemaVersion == 1 then .workItemRef = {"provider":"github","id":"99999","url":"https://github.com/melodic-software/claude-code-plugins/pull/99999"} else . end' "$TELEMETRY_NO_WORKITEM_RAW" | write_json telemetry-no-workitem-wrong-ref.jsonl)"
TELEMETRY_NO_WORKITEM_WRONG_REPO="$(jq -c 'if .schemaVersion == 1 then .repository = "other/repo" else . end' "$TELEMETRY_NO_WORKITEM_RAW" | write_json telemetry-no-workitem-wrong-repo.jsonl)"
TELEMETRY_NO_WORKITEM_WRONG_SPAN_ID="$(jq -c 'if .resourceSpans then .resourceSpans[0].scopeSpans[0].spans[0].attributes |= map(if .key == "automation.entity.id" then .value.stringValue = "99999" else . end) else . end' "$TELEMETRY_NO_WORKITEM_RAW" | write_json telemetry-no-workitem-wrong-span-id.jsonl)"
TELEMETRY_NO_WORKITEM_WRONG_SPAN_KIND="$(jq -c 'if .resourceSpans then .resourceSpans[0].scopeSpans[0].spans[0].attributes |= map(if .key == "automation.entity.kind" then .value.stringValue = "issue" else . end) else . end' "$TELEMETRY_NO_WORKITEM_RAW" | write_json telemetry-no-workitem-wrong-span-kind.jsonl)"
TELEMETRY_NO_WORKITEM_WRONG_SPAN_REPO="$(jq -c 'if .resourceSpans then .resourceSpans[0].scopeSpans[0].spans[0].attributes |= map(if .key == "automation.repository" then .value.stringValue = "other/repo" else . end) else . end' "$TELEMETRY_NO_WORKITEM_RAW" | write_json telemetry-no-workitem-wrong-span-repo.jsonl)"

ZIP_NO_WORKITEM_WRONG_PR="$(make_telemetry_zip "$TELEMETRY_NO_WORKITEM_WRONG_PR" telemetry-no-workitem-wrong-pr.zip)"
ZIP_NO_WORKITEM_WRONG_KIND="$(make_telemetry_zip "$TELEMETRY_NO_WORKITEM_WRONG_KIND" telemetry-no-workitem-wrong-kind.zip)"
ZIP_NO_WORKITEM_NO_BASE="$(make_telemetry_zip "$TELEMETRY_NO_WORKITEM_NO_BASE" telemetry-no-workitem-no-base.zip)"
ZIP_NO_WORKITEM_OTHER_BASE="$(make_telemetry_zip "$TELEMETRY_NO_WORKITEM_OTHER_BASE" telemetry-no-workitem-other-base.zip)"
ZIP_NO_WORKITEM_WRONG_REF="$(make_telemetry_zip "$TELEMETRY_NO_WORKITEM_WRONG_REF" telemetry-no-workitem-wrong-ref.zip)"
ZIP_NO_WORKITEM_WRONG_REPO="$(make_telemetry_zip "$TELEMETRY_NO_WORKITEM_WRONG_REPO" telemetry-no-workitem-wrong-repo.zip)"
ZIP_NO_WORKITEM_WRONG_SPAN_ID="$(make_telemetry_zip "$TELEMETRY_NO_WORKITEM_WRONG_SPAN_ID" telemetry-no-workitem-wrong-span-id.zip)"
ZIP_NO_WORKITEM_WRONG_SPAN_KIND="$(make_telemetry_zip "$TELEMETRY_NO_WORKITEM_WRONG_SPAN_KIND" telemetry-no-workitem-wrong-span-kind.zip)"
ZIP_NO_WORKITEM_WRONG_SPAN_REPO="$(make_telemetry_zip "$TELEMETRY_NO_WORKITEM_WRONG_SPAN_REPO" telemetry-no-workitem-wrong-span-repo.zip)"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_CAPTURED" MOCK_RUN_FILE="$RUN_CAPTURED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_CAPTURED" MOCK_ARTIFACT_ZIP_FILE="$ZIP_CAPTURED_NO_WORKITEM" \
  EVENT_NAME=workflow_run WR_RUN_ID="$CAPTURED_RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER="$CAPTURED_PR" WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=pass" "merge accepts captured PR-entity telemetry without workItemRef"
assert_has "$res" "verify-hold=false" "merge clears verify-hold on captured PR-entity telemetry without workItemRef"
assert_has "$res" "base-ref=main" "merge emits base-ref on captured PR-entity telemetry without workItemRef"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_CAPTURED" MOCK_RUNS_FILE="$RUNS_CAPTURED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_CAPTURED" MOCK_ARTIFACT_ZIP_FILE="$ZIP_CAPTURED_NO_WORKITEM" \
  EVENT_NAME=workflow_dispatch INPUT_PR="$CAPTURED_PR")"
assert_has "$res" "proceed=true" "merge workflow_dispatch proceeds on captured PR-entity telemetry without workItemRef"
assert_has "$res" "pipeline-outcome=pass" "merge workflow_dispatch resolves pass on captured PR-entity telemetry without workItemRef"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CAPTURED" MOCK_RUN_FILE="$RUN_CAPTURED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_CAPTURED" MOCK_ARTIFACT_ZIP_FILE="$ZIP_CAPTURED_NO_WORKITEM" \
  EVENT_NAME=workflow_run WR_RUN_ID="$CAPTURED_RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER="$CAPTURED_PR")"
assert_has "$res" "proceed=false" "unblock skips clean pass on captured PR-entity telemetry without workItemRef"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_CAPTURED" MOCK_RUN_FILE="$RUN_CAPTURED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_CAPTURED" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_WORKITEM_WRONG_PR" \
  EVENT_NAME=workflow_run WR_RUN_ID="$CAPTURED_RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER="$CAPTURED_PR" WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed when telemetry without workItemRef records another entityId"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true when telemetry without workItemRef records another entityId"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_CAPTURED" MOCK_RUN_FILE="$RUN_CAPTURED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_CAPTURED" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_WORKITEM_WRONG_KIND" \
  EVENT_NAME=workflow_run WR_RUN_ID="$CAPTURED_RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER="$CAPTURED_PR" WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed when telemetry without workItemRef has non-pr entityKind"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true when telemetry without workItemRef has non-pr entityKind"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_CAPTURED" MOCK_RUN_FILE="$RUN_CAPTURED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_CAPTURED" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_WORKITEM_NO_BASE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$CAPTURED_RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER="$CAPTURED_PR" WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge holds telemetry without workItemRef when baseRef is missing"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true on telemetry without workItemRef when baseRef is missing"
assert_has "$(cat "$RESOLVE_STDERR")" "::notice::Review run $CAPTURED_RUN_ID does not record the base branch it checked; run a fresh review of #$CAPTURED_PR." "merge reports missing baseRef on telemetry without workItemRef"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_CAPTURED" MOCK_RUN_FILE="$RUN_CAPTURED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_CAPTURED" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_WORKITEM_OTHER_BASE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$CAPTURED_RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER="$CAPTURED_PR" WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge holds telemetry without workItemRef when baseRef mismatches"
assert_has "$(cat "$RESOLVE_STDERR")" "::notice::Review run $CAPTURED_RUN_ID checked #$CAPTURED_PR against 'feat/parent', and its base branch is now 'main'; run a fresh review." "merge reports mismatched baseRef on telemetry without workItemRef"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_CAPTURED" MOCK_RUN_FILE="$RUN_CAPTURED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_CAPTURED" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_WORKITEM_WRONG_REF" \
  EVENT_NAME=workflow_run WR_RUN_ID="$CAPTURED_RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER="$CAPTURED_PR" WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed when present workItemRef.id mismatches PR number"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_CAPTURED" MOCK_RUN_FILE="$RUN_CAPTURED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_CAPTURED" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_WORKITEM_WRONG_REPO" \
  EVENT_NAME=workflow_run WR_RUN_ID="$CAPTURED_RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER="$CAPTURED_PR" WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed when lifecycle event repository mismatches"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_CAPTURED" MOCK_RUN_FILE="$RUN_CAPTURED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_CAPTURED" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_WORKITEM_WRONG_SPAN_ID" \
  EVENT_NAME=workflow_run WR_RUN_ID="$CAPTURED_RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER="$CAPTURED_PR" WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed when span automation.entity.id mismatches PR number"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_CAPTURED" MOCK_RUN_FILE="$RUN_CAPTURED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_CAPTURED" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_WORKITEM_WRONG_SPAN_KIND" \
  EVENT_NAME=workflow_run WR_RUN_ID="$CAPTURED_RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER="$CAPTURED_PR" WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed when span automation.entity.kind is not pr"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_CAPTURED" MOCK_RUN_FILE="$RUN_CAPTURED" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_CAPTURED" MOCK_ARTIFACT_ZIP_FILE="$ZIP_NO_WORKITEM_WRONG_SPAN_REPO" \
  EVENT_NAME=workflow_run WR_RUN_ID="$CAPTURED_RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER="$CAPTURED_PR" WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed when span automation.repository mismatches"

MAIN_TIP_SHA="cccccccccccccccccccccccccccccccccccccccc"
CTX_ARTIFACT_ID="15880226230"
COMMIT_PULLS_EMPTY="$(write_json commit-pulls-empty.json <<<'[]')"
DISPATCH_RUN_MAIN="$(jq --arg sha "$MAIN_TIP_SHA" '
  .event = "workflow_dispatch"
  | .head_branch = "main"
  | .head_sha = $sha
  | .pull_requests = []
  | .referenced_workflows = [
      {"path":"melodic-software/ci-workflows/.github/workflows/verify-trigger.yml@main","ref":"refs/heads/main"},
      {"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}
    ]
' "$RUN_PASS" | write_json dispatch-run-main.json)"
DISPATCH_RUN_ATTEMPT2="$(jq '.run_attempt = 2' "$DISPATCH_RUN_MAIN" | write_json dispatch-run-attempt2.json)"
DISPATCH_RUN_NON_MAIN="$(jq '.head_branch = "feat/other"' "$DISPATCH_RUN_MAIN" | write_json dispatch-run-non-main.json)"
DISPATCH_RUN_SPOOF_WF="$(jq '.referenced_workflows = [{"path":"melodic-software/ci-workflows/.github/workflows/verify-trigger.yml@main","ref":"refs/heads/main"},{"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@feat","ref":"refs/heads/feat"}]' "$DISPATCH_RUN_MAIN" | write_json dispatch-run-spoof-wf.json)"
DISPATCH_RUN_NO_VERIFY_WF="$(jq '.referenced_workflows = [{"path":"melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main","ref":"refs/heads/main"}]' "$DISPATCH_RUN_MAIN" | write_json dispatch-run-no-verify-wf.json)"
DISPATCH_RUN_UNTRUSTED_ACTOR="$(jq '.actor = {"login":"intruder","id":9999001,"type":"User"} | .triggering_actor = {"login":"intruder","id":9999001,"type":"User"}' "$DISPATCH_RUN_MAIN" | write_json dispatch-run-untrusted-actor.json)"
DISPATCH_RUN_BOT_ACTOR="$(jq '.actor = {"login":"melodic-automation-lanes[bot]","id":337595936,"type":"Bot"} | .triggering_actor = {"login":"melodic-automation-lanes[bot]","id":337595936,"type":"Bot"}' "$DISPATCH_RUN_MAIN" | write_json dispatch-run-bot-actor.json)"

VERIFY_CHECKS_PASS="$(write_json verify-checks-pass.json <<<'{"total_count":1,"check_runs":[{"id":910,"name":"Verify Trigger / Verify Trigger","app":{"slug":"github-actions"},"status":"completed","conclusion":"success"}]}')"
VERIFY_CHECKS_FAIL="$(jq '.check_runs[0].conclusion = "failure"' "$VERIFY_CHECKS_PASS" | write_json verify-checks-fail.json)"

ARTIFACTS_DISPATCH="$(jq --argjson cid "$CTX_ARTIFACT_ID" '
  (.artifacts[] | select(.id == $cid) | .name) = "automation-pr-context-21065-1"
' "$ARTIFACTS_VALID" | write_json artifacts-dispatch.json)"
ARTIFACTS_DISPATCH_ATT2="$(jq --argjson cid "$CTX_ARTIFACT_ID" '
  (.artifacts[] | select(.id == $cid) | .name) = "automation-pr-context-21065-2"
  | (.artifacts[] | select(.name == "automation-otel-review-21065-47405314875-1") | .name) = "automation-otel-review-21065-47405314875-2"
' "$ARTIFACTS_VALID" | write_json artifacts-dispatch-att2.json)"
ARTIFACTS_DISPATCH_AMBIGUOUS="$(jq '
  .artifacts += [(.artifacts[] | select(.name == "automation-otel-review-21065-47405314875-1") | .id = 15879452999 | .name = "automation-otel-review-99999-47405314875-1")]
' "$ARTIFACTS_DISPATCH" | write_json artifacts-dispatch-ambiguous.json)"
ARTIFACTS_DISPATCH_WRONG_RUN="$(jq '
  (.artifacts[] | select(.name == "automation-otel-review-21065-47405314875-1") | .workflow_run.id) = 99999999999
' "$ARTIFACTS_DISPATCH" | write_json artifacts-dispatch-wrong-run.json)"
ARTIFACTS_DISPATCH_OTHER_CTX="$(jq '
  .artifacts += [(.artifacts[] | select(.name == "automation-pr-context-21065-1") | .id = 15880226999 | .name = "automation-pr-context-99999-1")]
' "$ARTIFACTS_DISPATCH" | write_json artifacts-dispatch-other-ctx.json)"
ARTIFACTS_DISPATCH_EXPIRED_CTX="$(jq '
  (.artifacts[] | select(.name == "automation-pr-context-21065-1") | .expired) = true
' "$ARTIFACTS_DISPATCH" | write_json artifacts-dispatch-expired-ctx.json)"
ARTIFACTS_DISPATCH_NO_CTX="$(jq '
  .artifacts |= map(select(.name != "automation-pr-context-21065-1"))
' "$ARTIFACTS_DISPATCH" | write_json artifacts-dispatch-no-ctx.json)"

CTX_JSON_VALID="$(jq -cn --arg sha "$SHA" '{"schema_version":1,"pr_number":21065,"head_sha":$sha}' | write_json ctx-valid.json)"
CTX_JSON_STALE="$(jq -cn --arg sha "$OLD_SHA" '{"schema_version":1,"pr_number":21065,"head_sha":$sha}' | write_json ctx-stale.json)"
CTX_JSON_WRONG_PR="$(jq -cn --arg sha "$SHA" '{"schema_version":1,"pr_number":99999,"head_sha":$sha}' | write_json ctx-wrong-pr.json)"
ZIP_CTX_VALID="$(make_telemetry_zip "$CTX_JSON_VALID" ctx-valid.zip partition-summary.json)"
ZIP_CTX_STALE="$(make_telemetry_zip "$CTX_JSON_STALE" ctx-stale.zip partition-summary.json)"
ZIP_CTX_WRONG_PR="$(make_telemetry_zip "$CTX_JSON_WRONG_PR" ctx-wrong-pr.zip partition-summary.json)"

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_VALID" MOCK_PRC_RUNS_FILE="$PRC_RUNS_FAILED_ATT1" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge proceeds for verified workflow_dispatch review run on main"
assert_has "$res" "pr-number=21065" "merge emits PR number extracted from workflow_dispatch review artifact"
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
res="$(run_resolve resolve-merge.sh env TRUSTED_ACTORS_FILE="" MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_VALID" MOCK_PRC_RUNS_FILE="$PRC_RUNS_FAILED_ATT1" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge proceeds for workflow_dispatch review on main when TRUSTED_ACTORS_FILE is unset (Verify Trigger verified)"
assert_has "$res" "pipeline-outcome=pass" "merge resolves pass when TRUSTED_ACTORS_FILE is unset"

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_ATTEMPT2" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH_ATT2" MOCK_ARTIFACT_ZIP_FILE="$ZIP_ATTEMPT2" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_VALID" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge preserves run_attempt=2 for workflow_dispatch review run on main"
assert_has "$res" "pipeline-outcome=pass" "merge resolves pass on attempt 2 of workflow_dispatch review run on main"

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_STALE" MOCK_PRC_RUNS_FILE="$PRC_RUNS_FAILED_ATT1" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run whose recorded reviewed head_sha is stale"
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "merge does not trigger rerun-failed-jobs when workflow_dispatch reviewed head_sha is stale"
else
  fail "unexpected rerun-failed-jobs on stale workflow_dispatch review: $(cat "$RERUN_LOG")"
fi

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_WRONG_PR" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when context artifact records wrong pr_number"

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH_NO_CTX" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when context artifact is missing"

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH_EXPIRED_CTX" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when context artifact is expired"

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_NON_MAIN" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run on non-main branch"

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_ARTIFACTS_FILE="$ARTIFACTS_NONE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when automation-otel-review artifact is missing"

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH_AMBIGUOUS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when multiple PR automation-otel-review artifacts match"

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH_WRONG_RUN" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when artifact workflow_run.id mismatches"

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH_OTHER_CTX" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run holding another PR context artifact"

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_SPOOF_WF" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run with untrusted review-pull-request referenced_workflows"

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_NO_VERIFY_WF" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run missing verify-trigger referenced_workflows"

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_FAIL" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_VALID" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when Verify Trigger check run failed"

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_UNTRUSTED_ACTOR" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run triggered by untrusted actor"

res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_BOT_ACTOR" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run triggered by bot actor"

res="$(run_resolve resolve-merge.sh env TRUSTED_ACTORS_FILE="$TMP_ROOT/missing-trusted-actors.json" MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when configured TRUSTED_ACTORS_FILE is unreadable"

CTX_JSON_MALFORMED="$(write_json ctx-malformed.json <<<'not json')"
ZIP_CTX_MALFORMED="$(make_telemetry_zip "$CTX_JSON_MALFORMED" ctx-malformed.zip partition-summary.json)"
res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_PASS" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_MALFORMED" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge skips workflow_dispatch review run when context partition-summary.json is malformed"

STD_MOCK_DIR="$TMP_ROOT/standards-mock"
mkdir -p "$STD_MOCK_DIR/components/dependabot-policy" "$STD_MOCK_DIR/components/trusted-actors"
cp "$POLICY_JSON" "$STD_MOCK_DIR/components/dependabot-policy/policy.json"
cp "$TRUSTED_ACTORS_FIXTURE" "$STD_MOCK_DIR/components/trusted-actors/trusted-actors.json"
res="$(run_resolve resolve-merge.sh env TRUSTED_ACTORS_FILE="" STANDARDS_POLICY_FILE="$STD_MOCK_DIR/components/dependabot-policy/policy.json" MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_UNTRUSTED_ACTOR" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_only "$res" "proceed=false" "merge rejects untrusted workflow_dispatch actor via STANDARDS_POLICY_FILE sibling trusted-actors.json"

: >"$RERUN_LOG"
res="$(run_resolve resolve-merge.sh env MOCK_COMMIT_PULLS_FILE="$COMMIT_PULLS_EMPTY" MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$DISPATCH_RUN_MAIN" MOCK_JOBS_FILE="$JOBS_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_VERIFY_CHECKS_FILE="$VERIFY_CHECKS_PASS" MOCK_ARTIFACTS_FILE="$ARTIFACTS_DISPATCH" MOCK_ARTIFACT_ZIP_FILE="$ZIP_OTHER_BASE" MOCK_CTX_ARTIFACT_ID="$CTX_ARTIFACT_ID" MOCK_CTX_ARTIFACT_ZIP_FILE="$ZIP_CTX_VALID" MOCK_PRC_RUNS_FILE="$PRC_RUNS_FAILED_ATT1" MOCK_PRC_RUN_ID="$PRC_RUN_ID" MOCK_PRC_JOBS_FILE="$PRC_JOBS_ONLY_CI" MOCK_RERUN_LOG="$RERUN_LOG" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/on-pull-request-review.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$MAIN_TIP_SHA" WR_PR_NUMBER="" WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge holds workflow_dispatch review run when telemetry baseRef mismatches PR base branch"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true when workflow_dispatch telemetry baseRef mismatches"
if [[ ! -s "$RERUN_LOG" ]]; then
  ok "merge does not trigger rerun-failed-jobs when workflow_dispatch telemetry baseRef mismatches"
else
  fail "unexpected rerun-failed-jobs when workflow_dispatch baseRef mismatches: $(cat "$RERUN_LOG")"
fi

test_harness::report
