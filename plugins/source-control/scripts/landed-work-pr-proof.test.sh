#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/landed-work.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=landed-work-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/landed-work-test-fixtures.sh"

PR_BIN="$TEST_TMPDIR/pr-bin"
mkdir -p "$PR_BIN"
cat >"$PR_BIN/gh" <<'STUB'
#!/usr/bin/env bash
[[ -n "${GH_STUB_LOG:-}" ]] && printf '%s\n' "$*" | tr '\n' ' ' >>"$GH_STUB_LOG" && echo >>"$GH_STUB_LOG"
[[ -n "${GH_STUB_FAIL:-}" ]] && { printf 'gh stub:\tforced; failure\nsecond line\n' >&2; exit 1; }
after='' head='' expr='.'
while (($#)); do
  case "$1" in
  -f)
    [[ "$2" == after=* ]] && after="${2#after=}"
    [[ "$2" == head=* ]] && head="${2#head=}"
    shift
    ;;
  --jq) expr="$2"; shift ;;
  esac
  shift
done
[[ -n "$after" && "$after" == "${GH_STUB_FAIL_AFTER:-}" ]] && { echo 'gh stub: page failed' >&2; exit 1; }
[[ -n "$head" && -n "${GH_STUB_FAIL_HEAD:-}" ]] && { echo 'gh stub: API rate limit exceeded' >&2; exit 1; }
f="${GH_STUB_OUT:-/dev/null}${after:+.$after}${head:+.head-$head}"
[[ -f "$f.json" ]] && exec jq -r "$expr" "$f.json"
[[ -f "$f" ]] || f=/dev/null
jq -Rn '[inputs | split(" ")] as $l
  | {data: {repository: {pullRequests: {
      pageInfo: {hasNextPage: ($l | any(.[0] == "next")),
        endCursor: ([$l[] | select(.[0] == "next") | .[1]] | first)},
      nodes: (reduce ($l[] | select(.[0] != "next")) as $x ([];
        if $x[0] == "pr" then . + [{headRefName: $x[1], baseRefName: $x[2], commits: {nodes: []}}]
        elif $x[0] == "head" then .[-1].headRefOid = $x[1]
        else .[-1].commits.nodes += [{commit: {oid: $x[1]}}] end))}}}}' "$f" | jq -r "$expr"
STUB
chmod +x "$PR_BIN/gh"

W="$(mkfixture)" || exit 2
WT_PR="$TEST_TMPDIR/wt-pr"
git -C "$W" worktree add -q -b feat-pr "$WT_PR" main >/dev/null 2>&1
commit_in "$WT_PR" p1.txt "one" "pr commit one"
commit_in "$WT_PR" p2.txt "two" "pr commit two"
PR_C1="$(git -C "$WT_PR" rev-parse HEAD~1)"
PR_C2="$(git -C "$WT_PR" rev-parse HEAD)"
commit_in "$W" other.txt "other" "unrelated on main"
git -C "$W" push -q origin main >/dev/null 2>&1

OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"
R="$(row "$OUT" "wt-pr")"
assert_eq "pr proof: without the flag the row is not landed" "no" "$(col "$R" $C_LANDED)"

run_pr() {
  PATH="$PR_BIN:$PATH" GH_STUB_OUT="$1" GH_STUB_FAIL="${2:-}" \
    bash "$ENGINE" --repo-dir "$W" --no-peers --merged-pr-proof
}

printf 'pr feat-pr main\nhead %s\ncommit %s\ncommit %s\n' "$PR_C2" "$PR_C1" "$PR_C2" >"$TEST_TMPDIR/pr-head-equal"
printf 'pr feat-pr feat-stack-base\nhead %s\ncommit %s\ncommit %s\n' "$PR_C2" "$PR_C1" "$PR_C2" >"$TEST_TMPDIR/pr-stacked"
printf 'pr feat-other main\nhead %s\ncommit %s\ncommit %s\n' "$PR_C2" "$PR_C1" "$PR_C2" >"$TEST_TMPDIR/pr-other-branch"
R="$(row "$(run_pr "$TEST_TMPDIR/pr-head-equal")" "wt-pr")"
assert_eq "pr proof: HEAD equal to the merged PR head is landed" "yes" "$(col "$R" $C_LANDED)"
assert_eq "pr proof: method names the PR head" "merged-pr-head" "$(col "$R" $C_METHOD)"
assert_eq "pr proof: risk is landed" "landed" "$(col "$R" $C_RISK)"
assert_not_contains "pr proof: the reason carries no stale not-landed text" "$(col "$R" $C_REASON)" "head-differs"

R="$(row "$(run_pr "$TEST_TMPDIR/pr-stacked")" "wt-pr")"
assert_eq "pr proof: a PR merged into a non-base branch is not landed" "no" "$(col "$R" $C_LANDED)"

R="$(row "$(run_pr "$TEST_TMPDIR/pr-other-branch")" "wt-pr")"
assert_eq "pr proof: another branch's merged PR is not landed" "no" "$(col "$R" $C_LANDED)"
assert_contains "pr proof: the reason names the missing PR" "$(col "$R" $C_REASON)" "no-merged-pr-into-main-for-branch"
assert_not_contains "pr proof: a short listing is not called full" "$(col "$R" $C_REASON)" "in-newest-"

R="$(row "$(PATH="$PR_BIN:$PATH" GH_STUB_OUT="$TEST_TMPDIR/pr-other-branch" \
  bash "$ENGINE" --repo-dir "$W" --no-peers --merged-pr-proof --merged-pr-limit 1)" "wt-pr")"
assert_eq "pr proof: a branch absent from a full listing and from its own lookup is not landed" \
  "no" "$(col "$R" $C_LANDED)"
assert_contains "pr proof: the branch lookup's miss is named" "$(col "$R" $C_REASON)" "no-merged-pr-into-main-for-branch"
assert_not_contains "pr proof: a lookup's miss is not blamed on the window" "$(col "$R" $C_REASON)" "in-newest-"

R="$(row "$(PATH="$PR_BIN:$PATH" GH_STUB_OUT="$TEST_TMPDIR/pr-other-branch" GH_STUB_FAIL_HEAD=1 \
  bash "$ENGINE" --repo-dir "$W" --no-peers --merged-pr-proof --merged-pr-limit 1)" "wt-pr")"
assert_eq "pr proof: a failed branch lookup keeps the prior verdict" "no" "$(col "$R" $C_LANDED)"
assert_contains "pr proof: the failed branch lookup is named" "$(col "$R" $C_REASON)" \
  "merged-pr-read-failed:gh-pr-branch (gh stub: API rate limit exceeded)"

W_REAL="$(mkfixture)" || exit 2
REAL_BRANCH="fix/pr-verify-cap-head-fail"
WT_REAL="$TEST_TMPDIR/wt-real"
git -C "$W_REAL" worktree add -q -b "$REAL_BRANCH" "$WT_REAL" main >/dev/null 2>&1
commit_in "$WT_REAL" real.txt "real" "commit absent from the captured PR"
REAL_HEAD="$(git -C "$WT_REAL" rev-parse HEAD)"
REAL_JSON="$SCRIPT_DIR/fixtures/landed-work/branch-lookup-merged.json"
REAL_OUT="$TEST_TMPDIR/pr-real"
printf 'pr feat-other main\nhead %s\n' "$REAL_HEAD" >"$REAL_OUT"
mkdir -p "$REAL_OUT.head-fix"
cp "$REAL_JSON" "$REAL_OUT.head-$REAL_BRANCH.json"
run_real() {
  PATH="$PR_BIN:$PATH" GH_STUB_OUT="$REAL_OUT" \
    bash "$ENGINE" --repo-dir "$W_REAL" --no-peers --merged-pr-proof "$@"
}

R="$(row "$(run_real --merged-pr-limit 1)" "wt-real")"
assert_eq "pr proof: a captured out-of-window PR holding none of the local commits is not landed" \
  "no" "$(col "$R" $C_LANDED)"
assert_contains "pr proof: the captured lookup's PR is found and its commits compared" \
  "$(col "$R" $C_REASON)" "local-commits-not-all-in-merged-pr"
assert_not_contains "pr proof: the captured lookup's PR is not reported missing" \
  "$(col "$R" $C_REASON)" "no-merged-pr-into-main-for-branch"

jq --arg h "$REAL_HEAD" '.data.repository.pullRequests.nodes[0].headRefOid = $h' "$REAL_JSON" \
  >"$REAL_OUT.head-$REAL_BRANCH.json"
R="$(row "$(run_real --merged-pr-limit 1)" "wt-real")"
assert_eq "pr proof: a PR merged before a full listing's window still proves its branch" \
  "yes" "$(col "$R" $C_LANDED)"
assert_eq "pr proof: the out-of-window PR proves by its head" "merged-pr-head" "$(col "$R" $C_METHOD)"

R="$(row "$(run_real)" "wt-real")"
assert_eq "pr proof: a short listing never looks a branch up on its own" "no" "$(col "$R" $C_LANDED)"

printf 'pr feat-pr main\nhead %s\ncommit %s\ncommit %s\n' "0000000000000000000000000000000000000001" "$PR_C1" "$PR_C2" >"$TEST_TMPDIR/pr-commits-only"
R="$(row "$(run_pr "$TEST_TMPDIR/pr-commits-only")" "wt-pr")"
assert_eq "pr proof: every local commit in the PR commit list is landed" "yes" "$(col "$R" $C_LANDED)"
assert_eq "pr proof: method names the commit list" "merged-pr-commits" "$(col "$R" $C_METHOD)"

commit_in "$WT_PR" p3.txt "three" "later commit not in the PR"
R="$(row "$(run_pr "$TEST_TMPDIR/pr-commits-only")" "wt-pr")"
assert_eq "pr proof: a later commit not in the PR is not landed" "no" "$(col "$R" $C_LANDED)"
assert_contains "pr proof: the reason says why" "$(col "$R" $C_REASON)" "local-commits-not-all-in-merged-pr"

R="$(row "$(run_pr "$TEST_TMPDIR/pr-commits-only" 1)" "wt-pr")"
assert_eq "pr proof: a failed read keeps the prior verdict" "no" "$(col "$R" $C_LANDED)"
assert_contains "pr proof: the failed read is named" "$(col "$R" $C_REASON)" "merged-pr-read-failed:gh-pr-list"
assert_contains "pr proof: gh's own error is named" "$(col "$R" $C_REASON)" "gh-pr-list (gh stub: forced  failure)"
assert_not_contains "pr proof: only gh's first error line is kept" "$(col "$R" $C_REASON)" "second line"
assert_eq "pr proof: the error text adds no column" \
  "$(head -n 1 <<<"$OUT" | awk -F'\t' '{print NF}')" "$(awk -F'\t' '{print NF}' <<<"$R")"
OUT="$(bash "$ENGINE" --repo-dir "$W" --no-peers)"

BARE_OUT="$(cd "${ENGINE%/*}" && bash "${ENGINE##*/}" --repo-dir "$W" --no-peers)"
assert_eq "bare-name invocation emits the same rows" "$OUT" "$BARE_OUT"

W="$(mkfixture)" || exit 2
for n in 1 2 3; do
  git -C "$W" worktree add -q -b "feat-many-$n" "$TEST_TMPDIR/wt-many-$n" main >/dev/null 2>&1
  commit_in "$TEST_TMPDIR/wt-many-$n" "many$n.txt" "many $n" "many $n"
done
commit_in "$W" many-main.txt "main moves" "unrelated on main"
git -C "$W" push -q origin main >/dev/null 2>&1
MANY1="$(git -C "$TEST_TMPDIR/wt-many-1" rev-parse HEAD)"
MANY2="$(git -C "$TEST_TMPDIR/wt-many-2" rev-parse HEAD)"
printf 'pr feat-many-1 main\nhead %s\ncommit %s\npr feat-many-2 main\nhead %s\ncommit %s\n' \
  "$MANY1" "$MANY1" "$MANY2" "$MANY2" >"$TEST_TMPDIR/pr-many"
GH_LOG="$TEST_TMPDIR/gh-calls"
MANY_ERR="$TEST_TMPDIR/many.err"

: >"$GH_LOG"
OUT="$(PATH="$PR_BIN:$PATH" GH_STUB_OUT="$TEST_TMPDIR/pr-many" GH_STUB_LOG="$GH_LOG" \
  bash "$ENGINE" --repo-dir "$W" --no-peers --merged-pr-proof 2>"$MANY_ERR")"
assert_eq "pr listing: three unlanded worktrees make one gh call" "1" "$(grep -c . "$GH_LOG")"
assert_contains "pr listing: the call is one GraphQL query" "$(cat "$GH_LOG")" "api graphql"
assert_contains "pr listing: the query lists merged PRs" "$(cat "$GH_LOG")" "states: MERGED, baseRefName: \$base"
assert_contains "pr listing: the query reads newest first" "$(cat "$GH_LOG")" "orderBy: {field: UPDATED_AT, direction: DESC}"
assert_contains "pr listing: the query names the base" "$(cat "$GH_LOG")" "-f base=main"
assert_contains "pr listing: the query reads only commit oids" "$(cat "$GH_LOG")" "commits(first: 100) { nodes { commit { oid } } }"
assert_not_contains "pr listing: the call is not gh pr list --json" "$(cat "$GH_LOG")" "--json"
assert_not_contains "pr listing: the query asks for no commit authors" "$(cat "$GH_LOG")" "authors"
assert_not_contains "pr listing: the call is not scoped to one branch" "$(cat "$GH_LOG")" "headRefName:"
assert_contains "pr listing: the run reports its gh call count" "$(cat "$MANY_ERR")" "merged-pr-proof made 1 gh call(s)"
assert_eq "pr listing: the first branch is proven from the shared listing" \
  "yes" "$(col "$(row "$OUT" "wt-many-1")" $C_LANDED)"
assert_eq "pr listing: the second branch is proven from the shared listing" \
  "yes" "$(col "$(row "$OUT" "wt-many-2")" $C_LANDED)"
assert_eq "pr listing: a branch with no PR in the listing is not landed" \
  "no" "$(col "$(row "$OUT" "wt-many-3")" $C_LANDED)"

: >"$GH_LOG"
OUT="$(PATH="$PR_BIN:$PATH" GH_STUB_OUT="$TEST_TMPDIR/pr-many" GH_STUB_LOG="$GH_LOG" GH_STUB_FAIL=1 \
  bash "$ENGINE" --repo-dir "$W" --no-peers --merged-pr-proof 2>"$MANY_ERR")"
assert_eq "pr listing: a failed listing is read once" "1" "$(grep -c . "$GH_LOG")"
assert_contains "pr listing: a later row still names the failed read" \
  "$(col "$(row "$OUT" "wt-many-3")" $C_REASON)" "merged-pr-read-failed:gh-pr-list"

W2="$(mkfixture)" || exit 2
git -C "$W2" worktree add -q -b feat-many-1 "$TEST_TMPDIR/wt-other-repo" main >/dev/null 2>&1
commit_in "$TEST_TMPDIR/wt-other-repo" other1.txt "other repo" "other repo commit"
: >"$GH_LOG"
OUT="$(PATH="$PR_BIN:$PATH" GH_STUB_OUT="$TEST_TMPDIR/pr-many" GH_STUB_LOG="$GH_LOG" \
  bash "$ENGINE" --no-peers --merged-pr-proof \
  --worktree "$TEST_TMPDIR/wt-many-1" --worktree "$TEST_TMPDIR/wt-many-2" \
  --worktree "$TEST_TMPDIR/wt-other-repo" 2>"$MANY_ERR")"
assert_eq "pr listing: two repositories make two gh calls" "2" "$(grep -c . "$GH_LOG")"
assert_contains "pr listing: the count covers both repositories" "$(cat "$MANY_ERR")" "merged-pr-proof made 2 gh call(s)"

printf 'next c1\npr feat-many-1 main\nhead %s\ncommit %s\npr feat-gone main\nhead %s\ncommit %s\n' \
  "$MANY1" "$MANY1" "$MANY1" "$MANY1" >"$TEST_TMPDIR/pr-paged"
printf 'pr feat-many-2 main\nhead %s\ncommit %s\n' "$MANY2" "$MANY2" >"$TEST_TMPDIR/pr-paged.c1"
run_paged() {
  : >"$GH_LOG"
  PATH="$PR_BIN:$PATH" GH_STUB_OUT="$TEST_TMPDIR/pr-paged" GH_STUB_LOG="$GH_LOG" \
    bash "$ENGINE" --repo-dir "$W" --no-peers --merged-pr-proof "$@" 2>"$MANY_ERR"
}
OUT="$(run_paged)"
assert_eq "pr paging: two pages make two gh calls" "2" "$(grep -c . "$GH_LOG")"
assert_contains "pr paging: the count names each page" "$(cat "$MANY_ERR")" "merged-pr-proof made 2 gh call(s)"
assert_contains "pr paging: a page holds at most 100 PRs" "$(head -n 1 "$GH_LOG")" "-F first=100"
assert_not_contains "pr paging: the first page has no cursor" "$(head -n 1 "$GH_LOG")" "after="
assert_contains "pr paging: the second page follows the cursor" "$(sed -n 2p "$GH_LOG")" "-f after=c1"
assert_eq "pr paging: a PR on the second page proves its branch" \
  "yes" "$(col "$(row "$OUT" "wt-many-2")" $C_LANDED)"
assert_eq "pr paging: a PR on the first page still proves its branch" \
  "yes" "$(col "$(row "$OUT" "wt-many-1")" $C_LANDED)"

OUT="$(run_paged --merged-pr-limit 1)"
assert_eq "pr paging: a full first page stops the listing and looks up each missing branch" \
  "3" "$(grep -c . "$GH_LOG")"
assert_contains "pr paging: the page asks for no more than the limit" "$(head -n 1 "$GH_LOG")" "-F first=1 "
assert_contains "pr paging: a missing branch is looked up by name" "$(cat "$GH_LOG")" "-f head=feat-many-2"
assert_contains "pr paging: the branch lookup filters on the head branch" "$(cat "$GH_LOG")" "headRefName: \$head"
assert_contains "pr paging: the branch lookup reads newest first" "$(grep -F -- '-f head=feat-many-2' "$GH_LOG")" \
  "orderBy: {field: UPDATED_AT, direction: DESC}"
assert_not_contains "pr paging: a branch in the listing is not looked up" "$(cat "$GH_LOG")" "-f head=feat-many-1"
assert_contains "pr paging: the count includes the branch lookups" "$(cat "$MANY_ERR")" "merged-pr-proof made 3 gh call(s)"
assert_eq "pr paging: a PR past the limit with no branch match proves nothing" \
  "no" "$(col "$(row "$OUT" "wt-many-2")" $C_LANDED)"

OUT="$(run_paged --merged-pr-limit 3)"
assert_contains "pr paging: the last page asks only for what the limit leaves" "$(sed -n 2p "$GH_LOG")" "-F first=1 "

printf 'next c1\n' >"$TEST_TMPDIR/pr-empty"
printf 'pr feat-many-2 main\nhead %s\ncommit %s\n' "$MANY2" "$MANY2" >"$TEST_TMPDIR/pr-empty.c1"
: >"$GH_LOG"
OUT="$(PATH="$PR_BIN:$PATH" GH_STUB_OUT="$TEST_TMPDIR/pr-empty" GH_STUB_LOG="$GH_LOG" \
  bash "$ENGINE" --repo-dir "$W" --no-peers --merged-pr-proof 2>"$MANY_ERR")"
assert_eq "pr paging: an empty page stops the listing" "1" "$(grep -c . "$GH_LOG")"
assert_eq "pr paging: nothing past an empty page is read" "no" "$(col "$(row "$OUT" "wt-many-2")" $C_LANDED)"

OUT="$(GH_STUB_FAIL_AFTER=c1 run_paged)"
assert_eq "pr paging: a failed page proves nothing" "no" "$(col "$(row "$OUT" "wt-many-1")" $C_LANDED)"
assert_contains "pr paging: the failed page is named" \
  "$(col "$(row "$OUT" "wt-many-1")" $C_REASON)" "merged-pr-read-failed:gh-pr-list (gh stub: page failed)"

for BAD_LIMIT in 0 x; do
  bash "$ENGINE" --repo-dir "$W" --merged-pr-limit "$BAD_LIMIT" >/dev/null 2>&1
  rc=$?
  assert_eq "pr listing: --merged-pr-limit $BAD_LIMIT is a usage error" "2" "$rc"
done

[[ $FAILED -eq 0 ]] || exit 1
