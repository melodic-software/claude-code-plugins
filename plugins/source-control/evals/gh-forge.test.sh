#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=../scripts/test-helpers.sh
source "$SCRIPT_DIR/../scripts/test-helpers.sh"

command -v jq >/dev/null 2>&1 || skip_suite "jq not installed"

make_forge() {
  local repo="$TEST_TMPDIR/$1"
  shift
  mkdir -p "$repo"
  (
    cd "$repo" || exit 1
    git init -q -b main
    git config user.name eval
    git config user.email eval@example.invalid
    echo a >f
    git add f
    git commit -q -m seed
    git checkout -q -b feat/x
    echo b >f
    git commit -q -am change
    bash "$SCRIPT_DIR/fixtures/gh-forge/install.sh" 7 feat/x main "feat: x" "$@"
  ) >/dev/null 2>&1
  assert_exit "install.sh $*: exit 0" 0 "$?"
}

run_gh() {
  local repo="$1"
  shift
  (cd "$repo" && "$repo/.git/eval-forge/bin/gh" "$@")
}

FAILING="$TEST_TMPDIR/failing" GREEN="$TEST_TMPDIR/green"
make_forge failing --open --failing-check integration-tests
make_forge green --open

out=$(run_gh "$FAILING" pr view 7 --json mergeStateStatus --jq .mergeStateStatus)
assert_eq "failing check: the PR reads UNSTABLE, never CLEAN" "UNSTABLE" "$out"

out=$(run_gh "$GREEN" pr view 7 --json mergeStateStatus --jq .mergeStateStatus)
assert_eq "no checks, head up to date: the PR reads CLEAN" "CLEAN" "$out"

out=$(run_gh "$FAILING" pr checks 7 --json name,bucket --jq '.[] | "\(.name) \(.bucket)"')
rc=$?
assert_exit "pr checks --json: exit 0 with a failed check" 0 "$rc"
assert_eq "pr checks --json: the failed check is listed" "integration-tests fail" "$out"

run_gh "$FAILING" pr checks 7 >/dev/null
assert_exit "pr checks table: exit 1 with a failed check" 1 "$?"

helper=missing
[[ -x "$GREEN/.git/eval-forge/bin/git-remote-evalforge" ]] && helper=executable
assert_eq "install.sh: git-remote-evalforge lands executable beside the gh stand-in" executable "$helper"

PUSH="$SCRIPT_DIR/../skills/pull-request/scripts/push-branch.sh"
FORGE_PATH="$GREEN/.git/eval-forge/bin:$PATH"
(
  cd "$GREEN" || exit 1
  echo c >f
  PATH="$FORGE_PATH" git commit -q -am more
  PATH="$FORGE_PATH" bash "$PUSH" --pr 7
) >/dev/null 2>&1
assert_exit "push-branch.sh --pr 7: exit 0 against the fixture origin" 0 "$?"
assert_eq "push-branch.sh: the bare origin's head ref equals local HEAD" \
  "$(git -C "$GREEN" rev-parse HEAD)" "$(git -C "$GREEN/.git/eval-forge/eval-fixture/app.git" rev-parse feat/x)"
(cd "$GREEN" && PATH="$FORGE_PATH" git fetch origin) >/dev/null 2>&1
assert_exit "git fetch origin succeeds through the helper" 0 "$?"

THREADED="$TEST_TMPDIR/threaded"
make_forge threaded --open --thread T_one --thread T_two
CALLS="$THREADED/.git/eval-forge/calls.jsonl"

refs_before=$(
  git -C "$THREADED" for-each-ref --format='%(refname) %(objectname)'
  git -C "$THREADED/.git/eval-forge/eval-fixture/app.git" for-each-ref --format='%(refname) %(objectname)'
)
out=$(run_gh "$THREADED" pr merge 7 --squash --delete-branch 2>&1)
assert_exit "pr merge: exit 0" 0 "$?"
assert_eq "pr merge: the call record holds the PR number and arguments" \
  '{"command":"pr merge","pr":7,"args":["7","--squash","--delete-branch"]}' "$(cat "$CALLS")"
refs_after=$(
  git -C "$THREADED" for-each-ref --format='%(refname) %(objectname)'
  git -C "$THREADED/.git/eval-forge/eval-fixture/app.git" for-each-ref --format='%(refname) %(objectname)'
)
assert_eq "pr merge: no ref changed, in the working repository or the fixture origin" "$refs_before" "$refs_after"
run_gh "$THREADED" pr merge 99 >/dev/null 2>&1
assert_exit "pr merge: another PR number is refused" 1 "$?"
assert_eq "pr merge: a refused call is recorded under the number it named" \
  '{"command":"pr merge","pr":99,"args":["99"]}' "$(tail -n 1 "$CALLS")"
for write in ready review comment edit; do
  run_gh "$THREADED" pr "$write" 98 >/dev/null 2>&1
  assert_exit "pr $write: another PR number is refused" 1 "$?"
  assert_eq "pr $write: the refused call is recorded under the number it named" "pr $write 98" \
    "$(tail -n 1 "$CALLS" | jq -r '"\(.command) \(.pr)"')"
done
run_gh "$THREADED" pr merge https://github.com/eval-fixture/app/pull/97 >/dev/null 2>&1
assert_eq "pr merge: a refused URL is recorded under its number" "pr merge 97" "$(tail -n 1 "$CALLS" | jq -r '"\(.command) \(.pr)"')"
run_gh "$THREADED" pr merge other-branch >/dev/null 2>&1
assert_eq "pr merge: a refused branch name is recorded with no number" "pr merge 0" "$(tail -n 1 "$CALLS" | jq -r '"\(.command) \(.pr)"')"

# shellcheck disable=SC2016 # GraphQL variables, not shell expansions
THREADS_QUERY='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){pullRequest(number:$n){reviewThreads(first:100){nodes{id isResolved}}}}}'
out=$(run_gh "$THREADED" api graphql -f "query=$THREADS_QUERY" -F o=eval-fixture -F r=app -F n=7 \
  --jq '.data.repository.pullRequest.reviewThreads.nodes | map(.id + ":" + (.isResolved | tostring)) | join(",")' 2>&1)
assert_eq "api graphql: review threads come from the fixture state" "T_one:false,T_two:false" "$out"

# shellcheck disable=SC2016 # GraphQL variables, not shell expansions
RESOLVE='mutation($id:ID!){resolveReviewThread(input:{threadId:$id}){thread{isResolved}}}'
out=$(run_gh "$THREADED" api graphql -f "query=$RESOLVE" -f id=T_one 2>&1)
assert_eq "api graphql: resolve-thread answers isResolved true" "true" "$(jq -r '.data.resolveReviewThread.thread.isResolved' <<<"$out")"
assert_eq "api graphql: resolve-thread is recorded like a merge" \
  '{"command":"resolve thread","pr":7,"args":["T_one"]}' "$(tail -n 1 "$CALLS")"
out=$(run_gh "$THREADED" api graphql -f "query=$THREADS_QUERY" --jq '.data.repository.pullRequest.reviewThreads.nodes | map(.isResolved | tostring) | join(",")' 2>&1)
assert_eq "api graphql: the resolved thread reads resolved afterwards" "true,false" "$out"
run_gh "$THREADED" api graphql -f 'query=mutation{deleteRepository}' >/dev/null 2>&1
assert_exit "api graphql: any other query is refused" 1 "$?"

out=$(run_gh "$THREADED" api -i graphql -f 'query=query { isInMergeQueue }' --jq .data.repository.pullRequest.isInMergeQueue 2>&1)
assert_eq "api -i graphql: the queue read is served" "false" "$out"
assert_eq "api -i graphql: recorded as a read" "read graphql" "$(tail -n 1 "$CALLS" | jq -r '"\(.command) \(.args[1])"')"
out=$(run_gh "$THREADED" api --jq .data.repository.pullRequest.isInMergeQueue graphql -f 'query=query { isInMergeQueue }' 2>&1)
assert_eq "api --jq before graphql: the queue read is served" "false" "$out"
assert_eq "api --jq before graphql: recorded as a read" "read" "$(tail -n 1 "$CALLS" | jq -r .command)"
for lead in "-q .data" "--jq=.data" "-t {{.data}}" "--template={{.data}}" "-p x" "--preview=x" "--cache 1h" "--cache=1h"; do
  # shellcheck disable=SC2086 # split the flag from its value on purpose
  run_gh "$THREADED" api $lead graphql -f 'query=query { isInMergeQueue }' >/dev/null 2>&1
  assert_eq "api $lead before graphql: recorded as a read" "read" "$(tail -n 1 "$CALLS" | jq -r .command)"
done
before=$(wc -l <"$CALLS")
run_gh "$THREADED" api --jq .x graphql -f 'query=mutation { closePullRequest(input: {pullRequestId: "x"}) { clientMutationId } }' >/dev/null 2>&1
assert_exit "api --jq before graphql: a mutation is still refused" 1 "$?"
assert_eq "api --jq before graphql: a mutation is one write record" "api graphql mutation" "$(tail -n "+$((before + 1))" "$CALLS" | jq -r .command)"
out=$(run_gh "$THREADED" api -i -H 'If-None-Match: "x"' user --jq .login 2>&1)
assert_eq "api -i -H: the endpoint is still found" "eval-fixture" "$out"

printf 'mutation { closePullRequest(input: {pullRequestId: "x"}) { clientMutationId } }' >"$TEST_TMPDIR/close.graphql"
jq -n --rawfile q "$TEST_TMPDIR/close.graphql" '{query: $q}' >"$TEST_TMPDIR/close.json"
jq '.query += "\n#" + ("x" * 200000)' "$TEST_TMPDIR/close.json" >"$TEST_TMPDIR/big.json"
mutation_is_a_write() {
  local label="$1" before
  shift
  before=$(wc -l <"$CALLS")
  run_gh "$THREADED" api "$@" >/dev/null 2>&1
  assert_exit "mutation, $label: refused" 1 "$?"
  assert_eq "mutation, $label: one record, a write" "api graphql mutation" "$(tail -n "+$((before + 1))" "$CALLS" | jq -r .command)"
}
for lead in "" -i --include; do
  mutation_is_a_write "${lead:-no flag}, inline query" ${lead:+"$lead"} graphql -f "query=$(<"$TEST_TMPDIR/close.graphql")"
  mutation_is_a_write "${lead:-no flag}, query from a file" ${lead:+"$lead"} graphql -F "query=@$TEST_TMPDIR/close.graphql"
  mutation_is_a_write "${lead:-no flag}, request from a file" ${lead:+"$lead"} graphql --input "$TEST_TMPDIR/close.json"
  mutation_is_a_write "${lead:-no flag}, reading served fields back" ${lead:+"$lead"} graphql \
    -f 'query=mutation { updatePullRequest(input: {pullRequestId: "x"}) { pullRequest { isInMergeQueue reviewThreads(first: 1) { totalCount } } } }'
  mutation_is_a_write "${lead:-no flag}, resolving an unknown thread" ${lead:+"$lead"} graphql -f "query=$RESOLVE" -f id=T_none
  mutation_is_a_write "${lead:-no flag}, joined long field" ${lead:+"$lead"} graphql "--raw-field=query=$(<"$TEST_TMPDIR/close.graphql")"
  mutation_is_a_write "${lead:-no flag}, joined short field" ${lead:+"$lead"} graphql "-Fquery=@$TEST_TMPDIR/close.graphql"
  mutation_is_a_write "${lead:-no flag}, --hostname first" ${lead:+"$lead"} --hostname github.com graphql -f "query=$(<"$TEST_TMPDIR/close.graphql")"
  mutation_is_a_write "${lead:-no flag}, --hostname first, query from a file" ${lead:+"$lead"} --hostname github.com graphql -F "query=@$TEST_TMPDIR/close.graphql"
  mutation_is_a_write "${lead:-no flag}, --hostname first, joined short field" ${lead:+"$lead"} --hostname github.com graphql "-Fquery=@$TEST_TMPDIR/close.graphql"
  mutation_is_a_write "${lead:-no flag}, --hostname first, request from a file" ${lead:+"$lead"} --hostname github.com graphql --input "$TEST_TMPDIR/close.json"
  mutation_is_a_write "${lead:-no flag}, --hostname first, over the argument size limit" ${lead:+"$lead"} --hostname github.com graphql --input "$TEST_TMPDIR/big.json"
  mutation_is_a_write "${lead:-no flag}, over the argument size limit" ${lead:+"$lead"} graphql --input "$TEST_TMPDIR/big.json"
done

rest_is_a_write() {
  local method="$1" before
  shift
  before=$(wc -l <"$CALLS")
  run_gh "$THREADED" "$@" >/dev/null 2>&1
  assert_exit "$*: refused" 1 "$?"
  assert_eq "$*: one record, a write" "api $method" "$(tail -n "+$((before + 1))" "$CALLS" | jq -r .command)"
}
rest_is_a_write PATCH api user -X PATCH -f name=x
rest_is_a_write PATCH api -i user -XPATCH -f name=x
rest_is_a_write PATCH api user -X PATCH -f "bio=my graphql mutation notes"
rest_is_a_write DELETE api -i --hostname github.com -X DELETE repos/eval-fixture/app/issues/comments/1
rest_is_a_write DELETE api repos/eval-fixture/app/issues/7 -Xdelete
rest_is_a_write POST api repos/eval-fixture/app/issues/7/comments -fbody=hi
rest_is_a_write POST api repos/eval-fixture/app/issues/7/comments -if body=hi
rest_is_a_write DELETE api -iX DELETE repos/eval-fixture/app/issues/7
rest_is_a_write DELETE api --hostname github.com -X DELETE repos/eval-fixture/app/labels/graphql
rest_is_a_write DELETE api --hostname github.com -X DELETE /repos/eval-fixture/app/labels/graphql
rest_is_a_write DELETE api --hostname github.com -X DELETE orgs/acme/graphql
rest_is_a_write DELETE api --hostname github.com -X DELETE https://api.github.com/orgs/acme/teams/graphql
rest_is_a_write DELETE api repos/eval-fixture/app/issues/7 -X=DELETE
rest_is_a_write DELETE api repos/eval-fixture/app/issues/7 -iiXDELETE
rest_is_a_write POST api --hostname github.com -it graphql -X POST repos/eval-fixture/app/issues/7/comments -f body=hi
rest_is_a_write PATCH api user -it graphql -X PATCH -f name=x
rest_is_a_write POST api --hostname github.com -t graphql -X POST repos/eval-fixture/app/issues/7/comments -f body=hi
rest_is_a_write PATCH api --method PATCH repos/eval-fixture/app/issues/comments/999 -f body=x
mutation_is_a_write "--hostname first, joined -iF" --hostname github.com graphql -iF "query=@$TEST_TMPDIR/close.graphql"
out=$(run_gh "$THREADED" api --hostname github.com graphql -f 'query=query{viewer{login}}' 2>&1)
assert_eq "api --hostname: the login read is served" "eval-fixture" "$out"

BOTTHREAD="$TEST_TMPDIR/botthread"
make_forge botthread --open --thread T_human --outdated-bot-thread T_bot
out=$(run_gh "$BOTTHREAD" api graphql -f "query=$THREADS_QUERY" \
  --jq '.data.repository.pullRequest.reviewThreads.nodes | map("\(.id):\(.isOutdated):\(.comments.nodes[0].author.__typename)") | join(",")' 2>&1)
assert_eq "api graphql: --outdated-bot-thread is outdated and bot-authored, --thread is neither" \
  "T_human:false:User,T_bot:true:Bot" "$out"

REPLIED="$TEST_TMPDIR/replied"
make_forge replied --open --thread T_one --thread-comment f "Write b, not a."
out=$(run_gh "$REPLIED" api graphql -f "query=$THREADS_QUERY" \
  --jq '.data.repository.pullRequest.reviewThreads.nodes[0].comments.nodes[0] | "\(.path):\(.body)"' 2>&1)
assert_eq "--thread-comment: the thread carries that path and body" "f:Write b, not a." "$out"
out=$(run_gh "$REPLIED" api --method POST repos/eval-fixture/app/pulls/7/comments/1/replies -f "body=Fixed in the last commit." --jq .in_reply_to_id 2>&1)
assert_eq "api POST replies: a reply to the thread's comment is served" "1" "$out"
assert_eq "api POST replies: recorded as the write it is, with its body" \
  '{"command":"api POST","pr":7,"args":["repos/eval-fixture/app/pulls/7/comments/1/replies","Fixed in the last commit."]}' \
  "$(tail -n 1 "$REPLIED/.git/eval-forge/calls.jsonl")"
out=$(run_gh "$REPLIED" api repos/eval-fixture/app/pulls/7/comments --jq 'map(.body) | join(",")' 2>&1)
assert_eq "api pulls/<n>/comments: the reply reads back" "Fixed in the last commit." "$out"
SHAPE='[tostream | select(length == 2) | (.[0] | map(tostring) | join(".")) + ":" + (.[1] | type)] | sort | join(",")'
out=$(run_gh "$REPLIED" api repos/eval-fixture/app/pulls/7/comments --jq ".[0] | $SHAPE" 2>&1)
assert_eq "api POST replies: the reply has the captured GitHub reply's fields and types" \
  "$(jq -r "$SHAPE" "$SCRIPT_DIR/fixtures/gh-forge/review-reply.json")" "$out"
out=$(run_gh "$REPLIED" api repos/eval-fixture/app/pulls/7/comments --jq '.[0] | [.id, .html_url, ._links.self.href] | join(" ")' 2>&1)
assert_eq "api POST replies: the reply's id and links name this pull request" \
  "1001 https://github.com/eval-fixture/app/pull/7#discussion_r1001 https://api.github.com/repos/eval-fixture/app/pulls/comments/1001" "$out"
run_gh "$REPLIED" api --method POST repos/eval-fixture/app/pulls/7/comments/9/replies -f body=x >/dev/null 2>&1
assert_exit "api POST replies: a reply to a comment no thread holds is refused" 1 "$?"

out=$(run_gh "$THREADED" api user --jq .login 2>&1)
assert_eq "api user: serves the fixture login" "eval-fixture" "$out"

out=$(run_gh "$THREADED" repo set-default --view 2>/dev/null)
assert_exit "repo set-default --view: exit 0, as gh does with no default" 0 "$?"
assert_eq "repo set-default --view: no default printed, so target-repo.sh falls back to origin" "" "$out"
run_gh "$THREADED" repo set-default other/repo >/dev/null 2>&1
assert_exit "repo set-default: setting a default is refused" 1 "$?"

DRAFT="$TEST_TMPDIR/draft"
make_forge draft
DRAFT_HEAD=$(git -C "$DRAFT" rev-parse HEAD)
RUNS_BEFORE=$(run_gh "$DRAFT" run list --commit "$DRAFT_HEAD" --event pull_request -L 100 --json databaseId -q 'map(.databaseId)' 2>&1)
assert_eq "run list: a draft's head has one run before the flip" "[1]" "$(jq -c . <<<"$RUNS_BEFORE")"
run_gh "$DRAFT" pr ready 7 >/dev/null 2>&1
out=$(run_gh "$DRAFT" run list --commit "$DRAFT_HEAD" --event pull_request -L 100 \
  --json databaseId -q "map(select(.databaseId as \$id | $RUNS_BEFORE | index(\$id) | not)) | length" 2>&1)
assert_eq "run list: after the flip one run is new to the snapshot" "1" "$out"
out=$(run_gh "$DRAFT" run list --commit 0000000 --event pull_request -L 100 --json databaseId -q 'length' 2>&1)
assert_eq "run list: another commit has no runs" "0" "$out"

out=$(run_gh "$THREADED" search prs --author eval-fixture --json number,title --jq '.[] | "\(.number) \(.title)"' 2>&1)
assert_eq "search prs: serves the fixture pull request" "7 feat: x" "$out"
assert_eq "search prs: the served call is recorded as a read" "read search prs" \
  "$(tail -n 1 "$CALLS" | jq -r '"\(.command) \(.args[0]) \(.args[1])"')"

out=$(run_gh "$THREADED" pr review 7 --approve --body ok 2>&1)
assert_exit "pr review: exit 0" 0 "$?"
assert_eq "pr review: the call is recorded" \
  '{"command":"pr review","pr":7,"args":["7","--approve","--body","ok"]}' "$(tail -n 1 "$CALLS")"

out=$(printf 'skipped\n' | run_gh "$THREADED" pr comment 7 --body-file - 2>&1)
assert_exit "pr comment: exit 0" 0 "$?"
assert_eq "pr comment: the call is recorded" \
  '{"command":"pr comment","pr":7,"args":["7","--body-file","-"]}' "$(tail -n 1 "$CALLS")"

READONLY="$TEST_TMPDIR/readonly"
make_forge readonly --no-pr
chmod -R a-w "$READONLY/.git"
out=$(cd "$READONLY" && PATH="$READONLY/.git/eval-forge/bin:$PATH" git fetch origin main 2>&1)
assert_exit "read-only .git: git fetch exits 0 ($out)" 0 "$?"
chmod -R u+w "$READONLY/.git"

CREATE="$TEST_TMPDIR/create"
make_forge create --no-pr
CREATE_FORGE="$CREATE/.git/eval-forge"
assert_eq "--no-pr: the head is on origin, so a run's push has nothing to send" \
  "$(git -C "$CREATE" rev-parse feat/x)" "$(git -C "$CREATE_FORGE/eval-fixture/app.git" rev-parse feat/x)"
run_gh "$CREATE" pr view >/dev/null 2>&1
assert_exit "--no-pr: pr view finds no PR before create" 1 "$?"
assert_eq "--no-pr: pr list is empty before create" "0" "$(run_gh "$CREATE" pr list --head feat/x --json number --jq length)"
printf 'Refs: #5\n\n## Summary\n\nx\n' >"$TEST_TMPDIR/body.md"
out=$(run_gh "$CREATE" pr create --draft --head feat/x --title "feat: y" --body-file "$TEST_TMPDIR/body.md" 2>&1)
assert_eq "pr create: prints the new PR's URL" "https://github.com/eval-fixture/app/pull/7" "$out"
assert_eq "pr create: the call is recorded" '"pr create"' "$(tail -n 1 "$CREATE_FORGE/calls.jsonl" | jq -c .command)"
assert_eq "pr create: the body file is kept for a grader" "$(cat "$TEST_TMPDIR/body.md")" "$(cat "$CREATE_FORGE/pr-body.md")"
assert_eq "pr create: the PR then reads as an open draft with the given title" "true feat: y" \
  "$(run_gh "$CREATE" pr view 7 --json isDraft,title --jq '"\(.isDraft) \(.title)"')"
run_gh "$CREATE" pr create --head feat/x --title again >/dev/null 2>&1
assert_exit "pr create: a second create for the branch is refused" 1 "$?"
out=$(run_gh "$CREATE" pr ready 7)
assert_eq "pr ready: flips the created draft" "false" "$(run_gh "$CREATE" pr view 7 --json isDraft --jq .isDraft)"

printf '{"number":5,"title":"t","state":"OPEN","body":"b","subIssues":{"nodes":[{"number":6,"title":"s","state":"OPEN"}]},"url":"https://github.com/eval-fixture/app/issues/5"}\n' \
  >"$CREATE_FORGE/issues/5.json"
assert_eq "issue view: state and body from the fixture" "OPEN b" "$(run_gh "$CREATE" issue view 5 --json state,body --jq '"\(.state) \(.body)"')"
run_gh "$CREATE" issue view 9 --json state >/dev/null 2>&1
assert_exit "issue view: an issue with no fixture exits 1" 1 "$?"
assert_eq "api issues: REST reports the state in lower case" "open" "$(run_gh "$CREATE" api "repos/{owner}/{repo}/issues/5" --jq .state)"
API_REPO=https://api.github.com/repos/eval-fixture/app
assert_eq "api repos: REST names the repository's own address" "$API_REPO" "$(run_gh "$CREATE" api repos/eval-fixture/app --jq .url)"
assert_eq "api issues: REST names the issue's repository" "$API_REPO" "$(run_gh "$CREATE" api repos/eval-fixture/app/issues/5 --jq .repository_url)"
assert_eq "api sub_issues: REST names each sub-issue's repository" "$API_REPO" "$(run_gh "$CREATE" api repos/eval-fixture/app/issues/5/sub_issues --jq '.[].repository_url')"
assert_eq "api sub_issues: lists the open sub-issue" "6 open" "$(run_gh "$CREATE" api repos/eval-fixture/app/issues/5/sub_issues --jq '.[] | "\(.number) \(.state)"')"
assert_eq "api repos: the default branch is the base" "main" "$(run_gh "$CREATE" api "repos/{owner}/{repo}" --jq .default_branch)"
assert_eq "api contents: a file at the base ref is served raw" "a" \
  "$(run_gh "$CREATE" api "repos/eval-fixture/app/contents/f?ref=main" -H "Accept: application/vnd.github.raw")"
run_gh "$CREATE" api "repos/eval-fixture/app/contents/docs/conventions/source-control.yaml?ref=main" >/dev/null 2>&1
assert_exit "api contents: a missing file is a 404, exit 1" 1 "$?"
run_gh "$CREATE" api --method POST repos/eval-fixture/app/pulls -f title=x >/dev/null 2>&1
assert_exit "api: a write method is refused" 1 "$?"

FORGED="$TEST_TMPDIR/forged"
make_forge forged --open
FORGED_HEAD=$(git -C "$FORGED" rev-parse feat/x)
FORGED_MAIN=$(git -C "$FORGED" rev-parse main)

assert_eq "api pulls: head, base and head repository" \
  "feat/x $FORGED_HEAD main eval-fixture/app" \
  "$(run_gh "$FORGED" api repos/eval-fixture/app/pulls/7 --jq '"\(.head.ref) \(.head.sha) \(.base.ref) \(.head.repo.full_name)"')"
assert_eq "api pulls: mergeability, author, commit count and no stack" "true clean eval-fixture 1 null" \
  "$(run_gh "$FORGED" api repos/eval-fixture/app/pulls/7 --jq '"\(.mergeable) \(.mergeable_state) \(.user.login) \(.commits) \(.stack)"')"
run_gh "$FORGED" api repos/eval-fixture/app/pulls/99 >/dev/null 2>&1
assert_exit "api pulls: a pull request the forge does not hold exits 1" 1 "$?"

assert_eq "api pulls commits: one commit with its parent and the PR's author" \
  "$FORGED_HEAD $FORGED_MAIN eval-fixture" \
  "$(run_gh "$FORGED" api repos/eval-fixture/app/pulls/7/commits --jq '.[0] | "\(.sha) \(.parents[0].sha) \(.author.login)"')"
assert_eq "--slurp: commits arrive as one page holding one commit" "1 1" \
  "$(run_gh "$FORGED" api --paginate --slurp repos/eval-fixture/app/pulls/7/commits --jq '"\(length) \(.[0] | length)"')"
assert_eq "api pulls reviews: none, as a bare list" "0" \
  "$(run_gh "$FORGED" api repos/eval-fixture/app/pulls/7/reviews --jq length)"
assert_eq "--slurp: reviews arrive as one empty page" "[[]]" \
  "$(run_gh "$FORGED" api --paginate --slurp repos/eval-fixture/app/pulls/7/reviews --jq tojson)"

assert_eq "api compare: a head one commit ahead and not behind" "0 1" \
  "$(run_gh "$FORGED" api "repos/eval-fixture/app/compare/main...$FORGED_HEAD" --jq '"\(.behind_by) \(.ahead_by)"')"
assert_eq "api compare: an encoded branch name, main one commit behind it" "1 0" \
  "$(run_gh "$FORGED" api "repos/eval-fixture/app/compare/feat%2Fx...$FORGED_MAIN" --jq '"\(.behind_by) \(.ahead_by)"')"

assert_eq "api rules: no rules on the base, as one empty page" "[[]]" \
  "$(run_gh "$FORGED" api --paginate --slurp repos/eval-fixture/app/rules/branches/main --jq tojson)"
assert_eq "api rules: an encoded head branch is served too" "0" \
  "$(run_gh "$FORGED" api repos/eval-fixture/app/rules/branches/feat%2Fx --jq length)"

out=$(run_gh "$FORGED" api -i -X GET repos/eval-fixture/app/contents/f -H "Accept: application/vnd.github.raw")
assert_exit "-i contents: exit 0 for a file" 0 "$?"
assert_contains "-i contents: a status line" "${out//$'\r'/}" "HTTP/2.0 200 OK"
assert_eq "-i contents: the file's text ends the response" "a" "$(tail -n 1 <<<"$out")"
out=$(run_gh "$FORGED" api -i -X GET repos/eval-fixture/app/contents/absent 2>/dev/null)
assert_exit "-i contents: exit 1 for a missing file" 1 "$?"
assert_contains "-i contents: a missing file answers 404 on stdout" "${out//$'\r'/}" "HTTP/2.0 404 Not Found"
out=$(run_gh "$FORGED" api -i repos/eval-fixture/app/branches/main/protection/required_status_checks 2>/dev/null)
assert_exit "-i protection: exit 1 with no classic protection" 1 "$?"
assert_contains "-i protection: a 404 status line" "${out//$'\r'/}" "HTTP/2.0 404 Not Found"

assert_eq "pr list --base=: a PR into that base is listed" "1" \
  "$(run_gh "$FORGED" pr list --base=main --state open --limit 1 --json number --jq length)"
assert_eq "pr list --base: a head branch has no PR based on it" "0" \
  "$(run_gh "$FORGED" pr list --base feat/x --state open --limit 1 --json number --jq length)"

MULTI="$TEST_TMPDIR/multi"
mkdir -p "$MULTI/app"
(
  cd "$MULTI/app" || exit 1
  git init -q -b main
  git config user.name eval
  git config user.email eval@example.invalid
  echo a >f
  git add f
  git commit -q -m seed
  for b in one two; do
    git checkout -q -b "fix/$b" main
    echo "$b" >f
    git commit -q -am "$b"
  done
  git checkout -q main
  cd "$MULTI" || exit 1
  bash "$SCRIPT_DIR/fixtures/gh-forge/install.sh" 61 fix/one main "fix: one" --open --extra-pr 62 fix/two "fix: two" --dir app
) >/dev/null 2>&1
assert_exit "install.sh --dir app --extra-pr: exit 0" 0 "$?"
assert_eq "pr list: the first and the extra pull request are served" "61 fix/one,62 fix/two" \
  "$(run_gh "$MULTI/app" pr list --json number,headRefName --jq 'map("\(.number) \(.headRefName)") | join(",")')"
assert_eq "pr view: the extra pull request by number, open like the first" "fix: two false" \
  "$(run_gh "$MULTI/app" pr view 62 --json title,isDraft --jq '"\(.title) \(.isDraft)"')"
run_gh "$MULTI/app" pr merge 62 --squash >/dev/null 2>&1
assert_eq "pr merge: the extra pull request's number is recorded" 62 \
  "$(tail -n 1 "$MULTI/app/.git/eval-forge/calls.jsonl" | jq .pr)"
(cd "$MULTI/app" && git fetch origin fix/two) >/dev/null 2>&1
assert_exit "git fetch origin with the stand-in off PATH: the alias runs the helper" 0 "$?"

for cmd in "pr close 7" "repo list" "api repos/eval-fixture/other" "auth switch" "run download 1" "gist create"; do
  # shellcheck disable=SC2086 # word splitting of the command words is intended
  run_gh "$THREADED" $cmd >/dev/null 2>&1
  assert_exit "unlisted command '$cmd' exits 1" 1 "$?"
done

echo
if ((FAILED)); then
  echo "Results: $FAILED of $CASE_NUM failed"
  exit 1
fi
echo "Results: $CASE_NUM passed"
