#!/usr/bin/env bash
# test-scope: .github/scripts/factory-pr-pipeline/*.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
# shellcheck source=/dev/null
. "$REPO_ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/resolve-factory-pipeline.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

mkdir -p "$TMP_ROOT/bin"
cat <<'EOF' >"$TMP_ROOT/bin/gh"
#!/usr/bin/env bash
set -euo pipefail
if [[ "$1" == "api" && "$2" == "graphql" ]]; then
  printf '%s\n' "${MOCK_GQL_RESPONSE:-}"
  exit 0
fi
shift
endpoint=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --jq | --arg | --argjson) shift 2 ;;
    --paginate) shift ;;
    -*) shift ;;
    *) endpoint="$1"; break ;;
  esac
done
empty_obj='{}'
case "$endpoint" in
  repos/o/r/commits/*/pulls*) printf '%s\n' "${MOCK_COMMIT_PULLS:-[]}" ;;
  repos/o/r/pulls/*) printf '%s\n' "${MOCK_PR:-$empty_obj}" ;;
  repos/o/r/actions/workflows/factory-pr-pipeline.yml/runs*) printf '%s\n' "${MOCK_RUNS:-$empty_obj}" ;;
  repos/o/r/check-suites/*/check-runs*) printf '%s\n' "${MOCK_CHECKS:-$empty_obj}" ;;
  repos/o/r/issues/*/comments*) printf '%s\n' "${MOCK_COMMENTS:-[]}" ;;
  *) echo "unexpected gh api endpoint: $endpoint" >&2; exit 2 ;;
esac
EOF
chmod +x "$TMP_ROOT/bin/gh"

SHA="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
OLD_SHA="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

run_resolve() {
  local script="$1"
  shift
  local out="$TMP_ROOT/out.txt"
  : >"$out"
  PATH="$TMP_ROOT/bin:$PATH" GITHUB_REPOSITORY="o/r" GITHUB_OUTPUT="$out" "$@" bash "$SELF_DIR/$script" >/dev/null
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

# --- resolve-merge.sh tests ---
res="$(run_resolve resolve-merge.sh env \
  MOCK_PR='{"state":"open","draft":false,"head":{"sha":"'"$SHA"'","repo":{"full_name":"o/r"}},"base":{"ref":"main","repo":{"full_name":"o/r"}}}' \
  MOCK_CHECKS='{"check_runs":[{"id":1,"app":{"slug":"github-actions"},"status":"completed","conclusion":"success"}]}' \
  MOCK_COMMENTS='[]' \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO=o/r WR_HEAD_SHA="$SHA" WR_SUITE_ID=55 WR_PR_NUMBER=42 WR_CONCLUSION=success)"
assert_has "$res" "proceed=true" "merge passes on clean PR with passing verdict check and no comment"
assert_has "$res" "pipeline-outcome=pass" "merge sets pipeline-outcome=pass"
assert_has "$res" "verify-hold=false" "merge sets verify-hold=false"

# shellcheck disable=SC2016
hold_comments='[{"user":{"login":"github-actions[bot]"},"body":"<!-- factory-pr-pipeline-verdict head='"$SHA"' -->\n### Factory PR Pipeline — `hold` (`aaaaaaa`)\n- **Hold reasons:** risk-prioritized"}]'
res="$(run_resolve resolve-merge.sh env \
  MOCK_PR='{"state":"open","draft":false,"head":{"sha":"'"$SHA"'","repo":{"full_name":"o/r"}},"base":{"ref":"main","repo":{"full_name":"o/r"}}}' \
  MOCK_CHECKS='{"check_runs":[{"id":1,"app":{"slug":"github-actions"},"status":"completed","conclusion":"success"}]}' \
  MOCK_COMMENTS="$hold_comments" \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO=o/r WR_HEAD_SHA="$SHA" WR_SUITE_ID=55 WR_PR_NUMBER=42 WR_CONCLUSION=success)"
assert_has "$res" "pipeline-outcome=hold" "merge detects hold from verdict comment"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true on hold"

res="$(run_resolve resolve-merge.sh env \
  MOCK_PR='{"state":"open","draft":false,"head":{"sha":"'"$SHA"'","repo":{"full_name":"o/r"}},"base":{"ref":"main","repo":{"full_name":"o/r"}}}' \
  MOCK_CHECKS='{"check_runs":[{"id":1,"app":{"slug":"github-actions"},"status":"completed","conclusion":"failure"}]}' \
  MOCK_COMMENTS='[]' \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO=o/r WR_HEAD_SHA="$SHA" WR_SUITE_ID=55 WR_PR_NUMBER=42 WR_CONCLUSION=failure)"
assert_has "$res" "pipeline-outcome=fail" "merge maps failed verdict check to pipeline-outcome=fail"
assert_has "$res" "verify-hold=true" "merge sets verify-hold=true on fail"

res="$(run_resolve resolve-merge.sh env EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO=fork/r WR_HEAD_SHA="$SHA" WR_SUITE_ID=55 WR_PR_NUMBER=42 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge skips fork workflow_run"

res="$(run_resolve resolve-merge.sh env \
  MOCK_PR='{"state":"open","draft":false,"head":{"sha":"'"$SHA"'","repo":{"full_name":"o/r"}},"base":{"ref":"main","repo":{"full_name":"o/r"}}}' \
  EVENT_NAME=workflow_run WR_RUN_PATH=.github/workflows/factory-pr-pipeline.yml WR_HEAD_REPO=o/r WR_HEAD_SHA="$OLD_SHA" WR_SUITE_ID=55 WR_PR_NUMBER=42 WR_CONCLUSION=success)"
assert_has "$res" "proceed=false" "merge skips stale workflow_run head"

res="$(run_resolve resolve-merge.sh env \
  MOCK_PR='{"state":"open","draft":false,"head":{"sha":"'"$SHA"'","repo":{"full_name":"o/r"}},"base":{"ref":"main","repo":{"full_name":"o/r"}}}' \
  MOCK_RUNS='{"workflow_runs":[{"id":99,"head_sha":"'"$SHA"'","head_repository":{"full_name":"o/r"},"status":"completed","conclusion":"success","check_suite_id":88}]}' \
  MOCK_CHECKS='{"check_runs":[{"id":1,"app":{"slug":"github-actions"},"status":"completed","conclusion":"success"}]}' \
  MOCK_COMMENTS='[]' \
  EVENT_NAME=workflow_dispatch INPUT_PR=42)"
assert_has "$res" "proceed=true" "merge resolves workflow_dispatch run"
assert_has "$res" "pipeline-outcome=pass" "merge workflow_dispatch resolves pass"

# --- resolve-unblock.sh tests ---
res="$(run_resolve resolve-unblock.sh env EVENT_NAME=workflow_run WR_NAME="PR Require Checks" WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO=o/r WR_HEAD_SHA="$SHA" WR_PR_NUMBER=42)"
assert_has "$res" "proceed=false" "unblock skips green PR Require Checks without querying"

res="$(run_resolve resolve-unblock.sh env EVENT_NAME=workflow_run WR_NAME="PR Require Checks" WR_EVENT=schedule WR_CONCLUSION=failure WR_HEAD_REPO=o/r WR_HEAD_SHA="$SHA")"
assert_has "$res" "proceed=false" "unblock skips non-PR schedule runs"

res="$(run_resolve resolve-unblock.sh env \
  MOCK_GQL_RESPONSE='{"data":{"repository":{"pullRequest":{"state":"OPEN","isDraft":false,"isCrossRepository":false,"headRefOid":"'"$SHA"'","headRepository":{"nameWithOwner":"o/r"},"baseRepository":{"nameWithOwner":"o/r"},"labels":{"pageInfo":{"hasNextPage":false},"nodes":[]},"reviewThreads":{"pageInfo":{"hasNextPage":false},"nodes":[{"isResolved":true}]},"comments":{"nodes":[]}}}}}' \
  EVENT_NAME=workflow_run WR_NAME="Factory PR Pipeline" WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO=o/r WR_HEAD_SHA="$SHA" WR_PR_NUMBER=42)"
assert_has "$res" "proceed=false" "unblock skips clean Factory PR Pipeline with 0 unresolved threads"

res="$(run_resolve resolve-unblock.sh env \
  MOCK_GQL_RESPONSE='{"data":{"repository":{"pullRequest":{"state":"OPEN","isDraft":false,"isCrossRepository":false,"headRefOid":"'"$SHA"'","headRepository":{"nameWithOwner":"o/r"},"baseRepository":{"nameWithOwner":"o/r"},"labels":{"pageInfo":{"hasNextPage":false},"nodes":[]},"reviewThreads":{"pageInfo":{"hasNextPage":false},"nodes":[{"isResolved":false}]},"comments":{"nodes":[]}}}}}' \
  EVENT_NAME=workflow_run WR_NAME="Factory PR Pipeline" WR_EVENT=pull_request WR_CONCLUSION=success WR_HEAD_REPO=o/r WR_HEAD_SHA="$SHA" WR_PR_NUMBER=42)"
assert_has "$res" "proceed=true" "unblock proceeds when unresolved review thread exists even on success conclusion"

res="$(run_resolve resolve-unblock.sh env \
  MOCK_GQL_RESPONSE='{"data":{"repository":{"pullRequest":{"state":"OPEN","isDraft":false,"isCrossRepository":false,"headRefOid":"'"$SHA"'","headRepository":{"nameWithOwner":"o/r"},"baseRepository":{"nameWithOwner":"o/r"},"labels":{"pageInfo":{"hasNextPage":false},"nodes":[{"name":"needs-human"}]},"reviewThreads":{"pageInfo":{"hasNextPage":false},"nodes":[]},"comments":{"nodes":[]}}}}}' \
  EVENT_NAME=workflow_run WR_NAME="PR Require Checks" WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO=o/r WR_HEAD_SHA="$SHA" WR_PR_NUMBER=42)"
assert_has "$res" "proceed=false" "unblock skips PR carrying needs-human hold label"

res="$(run_resolve resolve-unblock.sh env \
  MOCK_GQL_RESPONSE='{"data":{"repository":{"pullRequest":{"state":"OPEN","isDraft":false,"isCrossRepository":false,"headRefOid":"'"$SHA"'","headRepository":{"nameWithOwner":"o/r"},"baseRepository":{"nameWithOwner":"o/r"},"labels":{"pageInfo":{"hasNextPage":false},"nodes":[]},"reviewThreads":{"pageInfo":{"hasNextPage":false},"nodes":[]},"comments":{"nodes":[]}}}}}' \
  EVENT_NAME=workflow_run WR_NAME="PR Require Checks" WR_EVENT=pull_request WR_CONCLUSION=failure WR_HEAD_REPO=o/r WR_HEAD_SHA="$SHA" WR_PR_NUMBER=42)"
assert_has "$res" "proceed=true" "unblock proceeds on failing PR Require Checks"
assert_has "$res" "pr-number=42" "unblock emits pr-number=42"

test_harness::report
