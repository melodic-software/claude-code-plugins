#!/usr/bin/env bash
# test-scope: .github/scripts/factory-pr-pipeline/*.sh .github/scripts/factory-pr-pipeline/fixtures/*.json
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
  repos/*/actions/runs/*) cat "$MOCK_RUN_FILE" ;;
  repos/*/actions/workflows/factory-pr-pipeline.yml/runs*) cat "$MOCK_RUNS_FILE" ;;
  repos/*/check-suites/*/check-runs*) cat "$MOCK_CHECKS_FILE" ;;
  repos/*/issues/*/comments*) cat "$MOCK_COMMENTS_FILE" ;;
  *) echo "unexpected gh api endpoint: $endpoint" >&2; exit 2 ;;
esac
EOF
chmod +x "$TMP_ROOT/bin/gh"

REPO="melodic-software/claude-code-plugins"
SHA="$(jq -r '.head.sha' "$FIX_DIR/pr-21065.json")"
SHORT_SHA="${SHA:0:7}"
OLD_SHA="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
RUN_ID="$(jq -r '.id' "$FIX_DIR/workflow-run-47405314875.json")"

write_json() {
  local name="$1"
  cat >"$TMP_ROOT/$name"
  printf '%s\n' "$TMP_ROOT/$name"
}

PR_VALID="$(write_json pr-valid.json <"$FIX_DIR/pr-21065.json")"
PR_FORK="$(jq '.head.repo.full_name = "fork/claude-code-plugins"' "$PR_VALID" | write_json pr-fork.json)"
PR_DRAFT="$(jq '.draft = true' "$PR_VALID" | write_json pr-draft.json)"
PR_CLOSED="$(jq '.state = "closed"' "$PR_VALID" | write_json pr-closed.json)"

RUN_PASS="$(jq '.conclusion = "success"' "$FIX_DIR/workflow-run-47405314875.json" | write_json run-pass.json)"
RUN_FAIL="$(jq '.conclusion = "failure"' "$FIX_DIR/workflow-run-47405314875.json" | write_json run-fail.json)"
RUN_SPOOFED="$(jq '.referenced_workflows = [{"path":"melodic-software/ci-workflows/.github/workflows/factory-pr-pipeline.yml@feat","ref":"refs/heads/feat"}]' "$RUN_PASS" | write_json run-spoofed.json)"
RUNS_DISPATCH="$(jq '.workflow_runs[0].conclusion = "success"' "$FIX_DIR/workflow-runs-21065.json" | write_json runs-dispatch.json)"
RUNS_EMPTY="$(jq '.total_count = 0 | .workflow_runs = []' "$FIX_DIR/workflow-runs-21065.json" | write_json runs-empty.json)"

CHECKS_PASS="$FIX_DIR/check-runs-128195815879-verdict.json"
CHECKS_FAIL="$(jq '.check_runs[0].conclusion = "failure"' "$CHECKS_PASS" | write_json checks-fail.json)"

COMMENTS_HOLD="$FIX_DIR/comments-21065.json"
COMMENTS_NONE="$(jq '[.[] | select(.user.login != "github-actions[bot]")]' "$COMMENTS_HOLD" | write_json comments-none.json)"
COMMENTS_PASS="$(jq 'map(if .user.login == "github-actions[bot]" then .body |= sub("`hold`"; "`pass`") else . end)' "$COMMENTS_HOLD" | write_json comments-pass.json)"
COMMENTS_FAIL="$(jq 'map(if .user.login == "github-actions[bot]" then .body |= sub("`hold`"; "`fail`") else . end)' "$COMMENTS_HOLD" | write_json comments-fail.json)"
COMMENTS_STALE="$(jq 'map(if .user.login == "github-actions[bot]" then .body |= sub("'"$SHORT_SHA"'"; "deadbee") else . end)' "$COMMENTS_HOLD" | write_json comments-stale.json)"

GQL_SAFE="$(jq '.data.repository.pullRequest.files.nodes = [{"path":"plugins/example/README.md"}]' "$FIX_DIR/gql-pr-21065.json" | write_json gql-safe.json)"
GQL_CLEAN_PASS="$(jq '.data.repository.pullRequest.comments.nodes = [] | .data.repository.pullRequest.reviewThreads.nodes = [{"isResolved":true}]' "$GQL_SAFE" | write_json gql-clean-pass.json)"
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

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_COMMENTS_FILE="$COMMENTS_NONE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge holds closed when no verdict comment exists"
assert_has "$res" "pipeline-outcome=hold" "merge maps missing verdict comment to hold"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true when comment is absent"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_COMMENTS_FILE="$COMMENTS_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=pass" "merge accepts matching pass verdict comment"
assert_has "$res" "verify-hold=false" "merge clears verify-hold on matching pass verdict comment"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_COMMENTS_FILE="$COMMENTS_HOLD" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge detects hold from captured #21065 verdict comment"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true on hold"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_COMMENTS_FILE="$COMMENTS_FAIL" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=fail" "merge maps fail verdict comment to fail"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true on comment fail"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_PASS" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_COMMENTS_FILE="$COMMENTS_STALE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge fails closed on stale verdict comment SHA"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_FAIL" MOCK_CHECKS_FILE="$CHECKS_FAIL" MOCK_COMMENTS_FILE="$COMMENTS_NONE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=failure)"
assert_has "$res" "pipeline-outcome=fail" "merge maps failed verdict check to pipeline-outcome=fail"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUN_FILE="$RUN_SPOOFED" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_COMMENTS_FILE="$COMMENTS_NONE" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge rejects run with unpinned referenced_workflows"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_FORK" EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO=fork/r WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge skips fork workflow_run"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_DRAFT" EVENT_NAME=workflow_dispatch INPUT_PR=21065)"
assert_has "$res" "proceed=false" "merge skips draft PR"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_CLOSED" EVENT_NAME=workflow_dispatch INPUT_PR=21065)"
assert_has "$res" "proceed=false" "merge skips closed PR"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUNS_FILE="$RUNS_DISPATCH" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_COMMENTS_FILE="$COMMENTS_PASS" \
  EVENT_NAME=workflow_dispatch INPUT_PR=21065)"
assert_has "$res" "proceed=true" "merge resolves workflow_dispatch run"
assert_has "$res" "pipeline-outcome=pass" "merge workflow_dispatch resolves pass"

res="$(run_resolve resolve-merge.sh env MOCK_PR_FILE="$PR_VALID" MOCK_RUNS_FILE="$RUNS_EMPTY" MOCK_CHECKS_FILE="$CHECKS_PASS" MOCK_COMMENTS_FILE="$COMMENTS_NONE" \
  EVENT_NAME=workflow_dispatch INPUT_PR=21065)"
assert_has "$res" "pipeline-outcome=fail" "merge fails closed when workflow_dispatch has no completed pipeline run"

res="$(run_resolve resolve-unblock.sh env EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/pr-require-checks.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips green PR Require Checks without querying"

res="$(run_resolve resolve-unblock.sh env EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/untrusted.yml WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips spoofed workflow path"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_CLEAN_PASS" MOCK_RUN_FILE="$RUN_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=false" "unblock skips clean Factory PR Pipeline with 0 unresolved threads"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_SAFE" MOCK_RUN_FILE="$RUN_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock proceeds on hold verdict comment even when conclusion is success"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_UNRESOLVED" MOCK_RUN_FILE="$RUN_PASS" \
  EVENT_NAME=workflow_run WR_RUN_ID="$RUN_ID" WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO="$REPO" WR_HEAD_SHA="$SHA" WR_PR_NUMBER=21065)"
assert_has "$res" "proceed=true" "unblock proceeds when unresolved review thread exists"

res="$(run_resolve resolve-unblock.sh env MOCK_GQL_FILE="$GQL_PAGE1_PAGINATED" MOCK_GQL_PAGE2_FILE="$GQL_PAGE2_UNRESOLVED" MOCK_RUN_FILE="$RUN_PASS" \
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
