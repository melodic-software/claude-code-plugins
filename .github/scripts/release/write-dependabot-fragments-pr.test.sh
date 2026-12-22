#!/usr/bin/env bash
# test-scope: .github/scripts/release/write-dependabot-fragments-pr.sh .github/workflows/release-generate-dependabot-changelog-fragments.yml .github/scripts/release/fixtures/merge-queue-prs.json
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/release/write-dependabot-fragments-pr.sh"
FIXTURES="$ROOT/.github/scripts/release/fixtures"
WORKFLOW="$ROOT/.github/workflows/release-generate-dependabot-changelog-fragments.yml"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

if grep -qF 'run: bash .github/scripts/release/write-dependabot-fragments-pr.sh' "$WORKFLOW"; then
  ok "workflow invokes write-dependabot-fragments-pr.sh"
else
  fail "workflow does not invoke write-dependabot-fragments-pr.sh"
fi

WORK="$TMP_ROOT/work"
BIN="$TMP_ROOT/bin"
RUNNER="$TMP_ROOT/runner"
mkdir -p "$WORK/.changes/alpha" "$BIN" "$RUNNER"
printf -- '---\nbump: patch\n---\n\n### Changed\n\n- Bump.\n' >"$WORK/.changes/alpha/dependabot-1-12345678.md"
printf -- '---\nbump: patch\n---\n\n### Changed\n\n- Bump two.\n' >"$WORK/.changes/alpha/dependabot-2-87654321.md"
printf '%s\n' '.changes/alpha/dependabot-1-12345678.md' >"$RUNNER/fragments.txt"

cat >"$BIN/gh" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
jq_expr=""
args=("$@")
for ((i = 0; i < ${#args[@]}; i++)); do
  if [[ "${args[$i]}" == "--jq" && $((i + 1)) -lt ${#args[@]} ]]; then
    jq_expr="${args[$((i + 1))]}"
  fi
done
emit() {
  if [[ -n "$jq_expr" ]]; then
    jq -r "$jq_expr"
  else
    cat
  fi
}
case "$*" in
  *"api graphql"*)
    if [[ "${FAKE_MERGE_QUEUE_FAIL:-0}" == "1" ]]; then
      echo "gh: GraphQL error" >&2
      exit 1
    fi
    if [[ -n "${FAKE_MERGE_QUEUE_JSON:-}" ]]; then
      printf '%s\n' "$FAKE_MERGE_QUEUE_JSON" | emit
    else
      jq '.data.repository.pullRequests.nodes = []' "$FIXTURES/merge-queue-prs.json" | emit
    fi
    ;;
  *"pr list"*)
    if [[ -n "${FAKE_PR_NUMBER:-}" ]]; then
      jq --argjson n "$FAKE_PR_NUMBER" '.[0].number = $n' "$FIXTURES/pr-list.json" | emit
    else
      printf '[]\n' | emit
    fi
    ;;
  *"pulls/"*"/files"*)
    jq --arg f "${FAKE_PR_FILES:-.changes/alpha/dependabot-1-12345678.md}" '.[0].filename = $f' "$FIXTURES/pr-files.json" | emit
    ;;
  *"pr view"*"autoMergeRequest"*)
    if [[ "${FAKE_AUTO_MERGE:-true}" == "true" ]]; then
      emit <"$FIXTURES/pr-view-auto-merge-armed.json"
    else
      emit <"$FIXTURES/pr-view-auto-merge-null.json"
    fi
    ;;
  *"git/commits/"*)
    jq '.tree.sha = "1111111111111111111111111111111111111111"' "$FIXTURES/git-commit.json" | emit
    ;;
  *"git/trees"*)
    cat >>"$GH_PAYLOAD_LOG"
    printf '\n' >>"$GH_PAYLOAD_LOG"
    jq '.sha = "2222222222222222222222222222222222222222"' "$FIXTURES/git-tree.json" | emit
    ;;
  *"git/commits"*)
    cat >>"$GH_PAYLOAD_LOG"
    printf '\n' >>"$GH_PAYLOAD_LOG"
    jq '.sha = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"' "$FIXTURES/git-commit.json" | emit
    ;;
  *"git/ref/heads/"*)
    [[ "${FAKE_REF_EXISTS:-0}" == "1" ]] && exit 0
    exit 1
    ;;
  *"-X PATCH"*"git/refs/heads/"*)
    if [[ "${FAKE_PATCH_MERGE_QUEUE_422:-0}" == "1" ]]; then
      echo "gh: A pull request for this branch has been added to a merge queue. Branches that are queued for merging cannot be updated. To modify this branch, dequeue the associated pull request. (HTTP 422)" >&2
      exit 1
    fi
    if [[ "${FAKE_PATCH_FAIL:-0}" == "1" ]]; then
      echo "gh: Server Error (HTTP 500)" >&2
      exit 1
    fi
    ;;
  *"pr create"*)
    echo "https://github.com/o/r/pull/42"
    ;;
esac
SH
chmod +x "$BIN/gh"

log="$TMP_ROOT/gh.log"
payloads="$TMP_ROOT/payloads.log"
: >"$log"
: >"$payloads"
out="$(cd "$WORK" && PATH="$BIN:$PATH" FIXTURES="$FIXTURES" GH_LOG="$log" GH_PAYLOAD_LOG="$payloads" GITHUB_REPOSITORY=o/r MAIN_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
  RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] &&
  grep -q 'api -X POST repos/o/r/git/refs -f ref=refs/heads/release/dependabot-fragments -f sha=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' "$log" &&
  ! grep -q 'sha=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' "$log" &&
  grep -q 'pr create' "$log" &&
  grep -q 'pr merge 42 --repo o/r --auto --squash' "$log"; then
  ok "creates branch directly at the new commit, opens PR, and enables auto-merge"
else
  fail "create path failed: rc=$rc out='$out' log='$(cat "$log")'"
fi

: >"$log"
: >"$payloads"
out="$(cd "$WORK" && PATH="$BIN:$PATH" FIXTURES="$FIXTURES" GH_LOG="$log" GH_PAYLOAD_LOG="$payloads" FAKE_PR_NUMBER=42 FAKE_AUTO_MERGE=true GITHUB_REPOSITORY=o/r MAIN_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
  RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"Pull request #42 already holds these fragments; leaving it alone."* ]] &&
  ! grep -q 'git/trees' "$log" &&
  ! grep -q 'pr merge' "$log"; then
  ok "exits cleanly when open PR already carries the exact fragment set with auto-merge armed"
else
  fail "idempotent armed path failed: rc=$rc out='$out' log='$(cat "$log")'"
fi

: >"$log"
: >"$payloads"
out="$(cd "$WORK" && PATH="$BIN:$PATH" FIXTURES="$FIXTURES" GH_LOG="$log" GH_PAYLOAD_LOG="$payloads" FAKE_PR_NUMBER=42 FAKE_AUTO_MERGE=false GITHUB_REPOSITORY=o/r MAIN_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
  RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"Pull request #42 already holds these fragments; arming auto-merge."* ]] &&
  ! grep -q 'git/trees' "$log" &&
  grep -q 'pr merge 42 --repo o/r --auto --squash' "$log"; then
  ok "arms auto-merge when open PR holds the exact fragment set but is unarmed"
else
  fail "idempotent unarmed path failed: rc=$rc out='$out' log='$(cat "$log")'"
fi

printf '%s\n%s\n' '.changes/alpha/dependabot-1-12345678.md' '.changes/alpha/dependabot-2-87654321.md' >"$RUNNER/fragments.txt"
: >"$log"
: >"$payloads"
out="$(cd "$WORK" && PATH="$BIN:$PATH" FIXTURES="$FIXTURES" GH_LOG="$log" GH_PAYLOAD_LOG="$payloads" FAKE_PR_NUMBER=42 FAKE_REF_EXISTS=1 GITHUB_REPOSITORY=o/r MAIN_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
  RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] &&
  grep -q 'api -X PATCH repos/o/r/git/refs/heads/release/dependabot-fragments -f sha=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb -F force=true' "$log" &&
  ! grep -q 'sha=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' "$log" &&
  grep -q '"parents":\["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"\]' <(tr -d ' \n' <"$payloads") &&
  grep -q 'pr edit 42 --repo o/r --body-file' "$log" &&
  grep -q 'pr merge 42 --repo o/r --auto --squash' "$log"; then
  ok "updates existing PR branch atomically to the new commit without resetting to main"
else
  fail "update path failed: rc=$rc out='$out' log='$(cat "$log")' payloads='$(cat "$payloads")'"
fi

summary_file="$TMP_ROOT/step-summary.md"
: >"$log"
: >"$payloads"
: >"$summary_file"
mq_queued="$(jq -c '.data.repository.pullRequests.nodes[0] |= (.number = 42 | .url = "https://github.com/o/r/pull/42" | .isInMergeQueue = true | .headRepositoryOwner.login = "o" | .timelineItems.nodes = [])' "$FIXTURES/merge-queue-prs.json")"
out="$(cd "$WORK" && PATH="$BIN:$PATH" FIXTURES="$FIXTURES" GH_LOG="$log" GH_PAYLOAD_LOG="$payloads" \
  FAKE_PR_NUMBER=42 FAKE_REF_EXISTS=1 FAKE_MERGE_QUEUE_JSON="$mq_queued" GITHUB_STEP_SUMMARY="$summary_file" \
  GITHUB_REPOSITORY=o/r MAIN_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"#42 (https://github.com/o/r/pull/42) on release/dependabot-fragments is currently in the merge queue"* ]] &&
  grep -qF '#42 (https://github.com/o/r/pull/42)' "$summary_file" &&
  ! grep -q 'git/trees' "$log" &&
  ! grep -q -- '-X PATCH' "$log" &&
  ! grep -q 'pr edit' "$log"; then
  ok "skips cleanly with step summary when rolling PR has isInMergeQueue=true"
else
  fail "queued PR (isInMergeQueue) failed: rc=$rc out='$out' summary='$(cat "$summary_file")' log='$(cat "$log")'"
fi

: >"$log"
: >"$payloads"
: >"$summary_file"
mq_timeline="$(jq -c '.data.repository.pullRequests.nodes[0] |= (.number = 42 | .url = "https://github.com/o/r/pull/42" | .isInMergeQueue = false | .headRepositoryOwner.login = "o" | .timelineItems.nodes = [{"__typename":"AddedToMergeQueueEvent"}])' "$FIXTURES/merge-queue-prs.json")"
out="$(cd "$WORK" && PATH="$BIN:$PATH" FIXTURES="$FIXTURES" GH_LOG="$log" GH_PAYLOAD_LOG="$payloads" \
  FAKE_PR_NUMBER=42 FAKE_REF_EXISTS=1 FAKE_MERGE_QUEUE_JSON="$mq_timeline" GITHUB_STEP_SUMMARY="$summary_file" \
  GITHUB_REPOSITORY=o/r MAIN_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"currently in the merge queue"* ]] &&
  ! grep -q 'git/trees' "$log" &&
  ! grep -q -- '-X PATCH' "$log"; then
  ok "skips cleanly when latest timeline event is AddedToMergeQueueEvent"
else
  fail "queued PR (timeline) failed: rc=$rc out='$out' log='$(cat "$log")'"
fi

: >"$log"
: >"$payloads"
mq_fork="$(jq -c '.data.repository.pullRequests.nodes[0] |= (.number = 99 | .url = "https://github.com/o/r/pull/99" | .isInMergeQueue = true | .headRepositoryOwner.login = "outsider" | .timelineItems.nodes = [])' "$FIXTURES/merge-queue-prs.json")"
out="$(cd "$WORK" && PATH="$BIN:$PATH" FIXTURES="$FIXTURES" GH_LOG="$log" GH_PAYLOAD_LOG="$payloads" \
  FAKE_PR_NUMBER=42 FAKE_REF_EXISTS=1 FAKE_MERGE_QUEUE_JSON="$mq_fork" \
  GITHUB_REPOSITORY=o/r MAIN_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -q -- '-X PATCH repos/o/r/git/refs/heads/release/dependabot-fragments' "$log"; then
  ok "fork PR in merge queue does not block same-repo branch update"
else
  fail "fork PR in merge queue failed: rc=$rc out='$out' log='$(cat "$log")'"
fi

: >"$log"
: >"$payloads"
out="$(cd "$WORK" && PATH="$BIN:$PATH" FIXTURES="$FIXTURES" GH_LOG="$log" GH_PAYLOAD_LOG="$payloads" \
  FAKE_PR_NUMBER=42 FAKE_REF_EXISTS=1 FAKE_MERGE_QUEUE_FAIL=1 \
  GITHUB_REPOSITORY=o/r MAIN_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"::warning::Could not read the merge-queue state"* ]] &&
  grep -q -- '-X PATCH repos/o/r/git/refs/heads/release/dependabot-fragments' "$log"; then
  ok "GraphQL error warns and proceeds fail-open"
else
  fail "GraphQL fail-open path failed: rc=$rc out='$out' log='$(cat "$log")'"
fi

: >"$log"
: >"$payloads"
: >"$summary_file"
out="$(cd "$WORK" && PATH="$BIN:$PATH" FIXTURES="$FIXTURES" GH_LOG="$log" GH_PAYLOAD_LOG="$payloads" \
  FAKE_PR_NUMBER=42 FAKE_REF_EXISTS=1 FAKE_PATCH_MERGE_QUEUE_422=1 GITHUB_STEP_SUMMARY="$summary_file" \
  GITHUB_REPOSITORY=o/r MAIN_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"entered the merge queue before ref update"* ]] &&
  grep -qF 'entered the merge queue before ref update' "$summary_file" &&
  ! grep -q 'pr edit' "$log" &&
  ! grep -q 'pr merge' "$log"; then
  ok "skips cleanly if branch enters merge queue between check and PATCH (TOCTOU HTTP 422)"
else
  fail "TOCTOU 422 path failed: rc=$rc out='$out' log='$(cat "$log")'"
fi

: >"$log"
: >"$payloads"
out="$(cd "$WORK" && PATH="$BIN:$PATH" FIXTURES="$FIXTURES" GH_LOG="$log" GH_PAYLOAD_LOG="$payloads" \
  FAKE_PR_NUMBER=42 FAKE_REF_EXISTS=1 FAKE_PATCH_FAIL=1 \
  GITHUB_REPOSITORY=o/r MAIN_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa RUNNER_TEMP="$RUNNER" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"Server Error (HTTP 500)"* ]]; then
  ok "unrelated PATCH failure still exits non-zero and prints stderr"
else
  fail "unrelated PATCH failure path failed: rc=$rc out='$out'"
fi

test_harness::report
