# GitHub: pull-request ready for review

The GitHub commands behind the pull-request skill's
[ready-for-review phase](../../../../skills/pull-request/reference/ready-for-review.md). The phase
owns the order, the gates and the completion criteria; this file holds the commands and the GitHub
and `gh` facts behind them.

## Contents

- [Find the PR for the branch](#find-the-pr-for-the-branch)
- [Read the draft flag](#read-the-draft-flag)
- [Check for a hold](#check-for-a-hold)
- [Read the pre-ready steps at the base](#read-the-pre-ready-steps-at-the-base)
- [Record the head before the refresh](#record-the-head-before-the-refresh)
- [Read the base branch](#read-the-base-branch)
- [Refresh the base with a merge](#refresh-the-base-with-a-merge)
- [Read the base's review and signing rules](#read-the-bases-review-and-signing-rules)
- [Post the range-diff](#post-the-range-diff)
- [Read the diff](#read-the-diff)
- [Read the closing claims](#read-the-closing-claims)
- [Record the skipped steps](#record-the-skipped-steps)
- [Wait for the push's CI run](#wait-for-the-pushs-ci-run)
- [Flip to ready](#flip-to-ready)
- [Confirm a ready run](#confirm-a-ready-run)

## Find the PR for the branch

The repository is resolved once, before the PR, and every read and write below targets it
([target repository](../README.md#target-repository)): the writes name it, and the exported
`GH_REPO` carries it to every other `gh` call, the scripts' included. A shell that runs a later
block runs this block's first two lines first. A non-zero exit from `target-repo.sh` ends the phase with its stderr
reported. `<checkout>` is the checkout of the PR's repository the session works on, as
[2.5.3](../../../../skills/pull-request/reference/ready-for-review-publish.md), "2.5.3 Review and verify the updated head"
defines it, so neither the repository nor the branch depends on the shell's directory.

```bash
REPO=$(bash "<skill-dir>/scripts/target-repo.sh" --dir "<checkout>" --write) || exit 1
export GH_REPO="$REPO"
BRANCH=$(git -C "<checkout>" branch --show-current)
PR_NUMBER=$(gh pr view "$BRANCH" -R "$REPO" --json number -q '.number' 2>/dev/null)
```

## Read the draft flag

```bash
gh pr view "$PR_NUMBER" --json isDraft -q '.isDraft'
```

## Check for a hold

```bash
bash "<skill-dir>/scripts/check-ready-holds.sh" "$PR_NUMBER"               # a person drives the run
bash "<skill-dir>/scripts/check-ready-holds.sh" "$PR_NUMBER" --unattended  # no person drives it
```

Exit 0: no hold. Exit 3: held or superseded, one reason per line on stdout. Exit 2: a `gh` read
or a parse failed, so no hold was ruled out. Exit 1: a bad argument. Exit 5: `gh` or `jq` is
missing. The script reads the title, body and closing issue references with `gh pr view`, and
each closing issue's state over REST. It reads no labels: `do-not-merge` holds the merge, not the
flip.

## Read the pre-ready steps at the base

The PR's own base branch, in the PR's own base repository. The repository comes from the PR's
URL, which names the base repository, never from gh's `{owner}/{repo}` default: in a fork
checkout with no upstream remote, that default resolves to the fork the PR's author controls.
Given `--repo`, the reader fetches the file at the base itself (`gh api -i -X GET` with
`-f ref=`) and reads the base repository's default branch from that same repository, so nothing
is piped into it and the caller supplies no default branch. Only a 404 means no file; any other
failure (auth, 5xx, no response, an unread default branch) fails closed. It honors the list only
when the base is that default branch. A failed lookup below leaves its value empty, and the reader
fails closed on it.

```bash
BASE=$(gh pr view "$PR_NUMBER" --json baseRefName -q '.baseRefName') || BASE=""
BASE_REPO=$(gh pr view "$PR_NUMBER" --json url -q '.url | split("/")[3:5] | join("/")') || BASE_REPO=""
bash "<skill-dir>/scripts/read-pre-ready.sh" --repo "$BASE_REPO" --base "$BASE"
```

`verify-gate.sh record --from-pre-ready` (2.5.3) takes the same `--repo` and `--base` and runs
this same read itself.

## Record the head before the refresh

The wait block below reads `HEAD_BEFORE`: run it in the same shell as this line, or set
`HEAD_BEFORE` at its top from this line's value. When 2.5.2 is skipped, still run this line,
before the push.

```bash
HEAD_BEFORE=$(gh pr view "$PR_NUMBER" --json headRefOid -q '.headRefOid') || exit 1
```

## Read the base branch

```bash
BASE=$(gh pr view "$PR_NUMBER" --json baseRefName -q '.baseRefName')
```

## Refresh the base with a merge

Never on a Dependabot head: `delegate` requests its rebase instead, as
[merge.md, Behind-branch exceptions](merge.md#behind-branch-exceptions) says.

The update names the decision's `head_sha` as `expected_head_sha`, pinning it to that decision. We
wait up to 60 seconds for the head to leave `head_sha` before fetching it; `UPDATED=0` after the
block is a failed update. `DECISION` is the decision the phase read; a run that lost it reads it
again. `<branch-checkout>` is the checkout holding the branch, as the phase's
[update sequence](../../../../skills/pull-request/reference/ready-for-review.md), "Decide and carry out the update"
defines it.

```bash
DECISION_HEAD=$(jq -r .head_sha <<<"$DECISION") || exit 1
[ -n "$DECISION_HEAD" ] && [ "$DECISION_HEAD" != unknown ] || exit 1

UPDATED=0
if gh api --method PUT "repos/$REPO/pulls/$PR_NUMBER/update-branch" \
  -f expected_head_sha="$DECISION_HEAD" >/dev/null; then
  bash "<skill-dir>/scripts/ready-wait.sh" head-left --pr "$PR_NUMBER" --sha "$DECISION_HEAD" && UPDATED=1
fi
[ "$UPDATED" = 1 ] && git -C "<branch-checkout>" fetch "$REMOTE" "$BRANCH" &&
  git -C "<branch-checkout>" merge --ff-only FETCH_HEAD
```

- **Pointer**: when checking the update's parameter and responses, fetch
  [update a pull request branch](https://docs.github.com/en/rest/pulls/pulls#update-a-pull-request-branch)
  live.

The PR's head commit, for the completion check:

```bash
gh pr view "$PR_NUMBER" --json headRefOid -q '.headRefOid'
```

## Read the base's review and signing rules

Both answers come from the base's rulesets and, where one exists, its classic branch protection. A
protection read that fails counts as no rule.

```bash
RULES=$(gh api --paginate --slurp "repos/$REPO/rules/branches/$BASE" | jq -c 'add // []')
CLASSIC=$(gh api "repos/$REPO/branches/$BASE/protection" 2>/dev/null) || CLASSIC='{}'
# true: an update dismisses approvals
jq -nr --argjson r "$RULES" --argjson c "$CLASSIC" 'any($r[]; .type == "pull_request"
  and .parameters.dismiss_stale_reviews_on_push == true)
  or $c.required_pull_request_reviews.dismiss_stale_reviews == true'
# true: the base requires signed commits
jq -nr --argjson r "$RULES" --argjson c "$CLASSIC" 'any($r[]; .type == "required_signatures")
  or $c.required_signatures.enabled == true'
```

Whether the head commit is signed, for the same choice:

```bash
git -C "<branch-checkout>" cat-file commit HEAD | grep -q '^gpgsig' && echo signed
```

- **Pointer**: when checking the rule names, fetch
  [get rules for a branch](https://docs.github.com/en/rest/repos/rules#get-rules-for-a-branch) live;
  for the classic fields, fetch
  [get branch protection](https://docs.github.com/en/rest/branches/branch-protection#get-branch-protection)
  live.

## Post the range-diff

Exit 0 means the pull request has a reviewer: a person's review, or a review request. Post the
comparison after the push, in one conversation comment.

```bash
PEOPLE=$(gh api --paginate --slurp "repos/$REPO/pulls/$PR_NUMBER/reviews" |
  jq 'add // [] | map(select(.user.type != "Bot")) | length')
REQUESTED=$(gh pr view "$PR_NUMBER" --json reviewRequests -q '.reviewRequests | length')
[ "${PEOPLE:-0}" -gt 0 ] || [ "${REQUESTED:-0}" -gt 0 ]
```

```bash
{
  echo 'Rebased onto the base. Before and after (`git range-diff`):'
  echo '```text'
  cat "$RANGE_DIFF_FILE"
  echo '```'
} | gh pr comment "$PR_NUMBER" -R "$REPO" --body-file -
```

## Read the diff

```bash
gh pr diff "$PR_NUMBER"
```

## Read the closing claims

The issues GitHub would close on merge, each with its repository, then each issue's body and open
sub-issues read in that repository, and the body's `Siblings:` line. Unlike the Refs issue read,
no read here swallows a failure: a non-zero exit or an empty body is a failed read, which the
phase counts as not delivered.

```bash
CLAIMS=$(gh pr view "$PR_NUMBER" --json closingIssuesReferences \
  -q '.closingIssuesReferences[] | "\(.repository.owner.login)/\(.repository.name) \(.number)"') || exit 1
while read -r ISSUE_REPO ISSUE_NUM; do
  [[ -n "$ISSUE_NUM" ]] || continue
  gh issue view "$ISSUE_NUM" --repo "$ISSUE_REPO" --json state,body,subIssues   # a failure here is a failed read
done <<< "$CLAIMS"
gh pr view "$PR_NUMBER" --json body -q '.body' | grep -E '^Siblings: '
```

## Record the skipped steps

One conversation comment per run, after the hold re-check and right before the flip. One
`--step` per step `--skip` removed; the comment is built in full before it is posted, so a failed
build posts nothing:

```bash
LOGIN=$(gh api user --jq .login) || exit 1
COMMENT=$(bash "<skill-dir>/scripts/ready-skip-comment.sh" --login "$LOGIN" \
  --reason "$REASON" --step code-review) || exit 1
printf '%s\n' "$COMMENT" | gh pr comment "$PR_NUMBER" -R "$REPO" --body-file -
```

`check-ready-holds.sh` reads no comments, so the skip comment cannot set or lift a hold.

## Wait for the push's CI run

The run lists here and below name no workflow: they count every `pull_request` run for the head
SHA, so they work in any repository without knowing its CI file name. A run listed for the head
SHA means the push's event reached the workflows; the wait never looks at a run's result. The push
starts one run per workflow, possibly a few seconds apart, so the wait ends only when the count is
above zero and unchanged across two reads, keeping a late sibling out of the flip's snapshot. Skip
the wait when the head is unchanged, but still run the `PR_TREE` and `HEAD_SHA` assignments, which
the flip block reads.

`HEAD_SHA` is the PR worktree's HEAD, the commit the verify gate recorded: `pr-worktree.sh`
finds the worktree that has the PR's head branch checked out with the PR's head commit in its
history, whichever checkout the shell sits in, and exits non-zero when none has. `<checkout>` is
the checkout the phase names
([PR worktree](../../../../skills/pull-request/reference/ready-for-review-publish.md), "2.5.3 Review and verify the updated head"),
and the flip's `verify-gate.sh check` reads the record through `--dir "$PR_TREE"`. GitHub's
`headRefOid` can lag a push by a read, so the block waits up to 60 seconds for the PR's head
to equal `HEAD_SHA` instead of trusting the first read. A head that never matches (a peer push, a push that failed, local commits never
pushed) leaves `HEAD_MATCH=0`, and the flip below refuses.

```bash
PR_TREE=$(bash "<skill-dir>/scripts/pr-worktree.sh" --pr "$PR_NUMBER" --dir "<checkout>") || exit 1
HEAD_SHA=$(git -C "$PR_TREE" rev-parse HEAD) || exit 1
HEAD_MATCH=0
bash "<skill-dir>/scripts/ready-wait.sh" head --pr "$PR_NUMBER" --sha "$HEAD_SHA" && HEAD_MATCH=1
if [ "$HEAD_SHA" != "$HEAD_BEFORE" ]; then
  FOUND=0
  bash "<skill-dir>/scripts/ready-wait.sh" push-runs --sha "$HEAD_SHA" && FOUND=1
fi
printf '%s\n' "PR_TREE=$PR_TREE" "HEAD_SHA=$HEAD_SHA" "HEAD_MATCH=$HEAD_MATCH" "FOUND=${FOUND:-skipped}"
```

`FOUND=0` after the wait is a timeout: report it and flip anyway.

The waits live in `ready-wait.sh`, whose `--help` gives each one's limit and reads. `head` and
`head-left` wait on the pull request's events and read its head when the stream attaches and
after each event. No event marks a run's registration, so `push-runs` and `ready-run` read the
run list every 10 seconds over REST, where an unchanged answer costs no rate limit. The command
the session runs holds no `sleep` loop, which the guardrails `block-pr-poller` guard refuses in a
Monitor or background Bash command. The waits can run for minutes, so run this block alone, in the background
when needed, and read its last four lines when it finishes: they name `PR_TREE`, `HEAD_SHA`,
`HEAD_MATCH` and `FOUND` (`skipped` when the head was unchanged), so a timeout shows. Never put the
flip in this command: the phase runs the hold re-check and the closing-claims check between the
wait and the flip, and stops in draft when either fails. Then run the flip and the confirmation
below as one command of their own, which share `RUNS_BEFORE`, `FLIP` and `ready_run_seen`, setting
`PR_TREE`, `HEAD_SHA`, `HEAD_MATCH` and `FOUND` at its top from the values this block printed.

`--commit` and `--event` filter the list server side, and `-L 100` lifts the default page so a
repository with many workflows is counted in full; `ready-wait.sh` sends the same filters as
`head_sha`, `event` and `per_page=100`. Pointer:
[gh run list](https://cli.github.com/manual/gh_run_list) for the flags and the default limit;
[list workflow runs for a repository](https://docs.github.com/en/rest/actions/workflow-runs#list-workflow-runs-for-a-repository)
for the REST parameters.

## Flip to ready

Snapshot the head's run ids first, so the confirmation can tell a run the flip started from an
earlier draft one:

```bash
RUNS_BEFORE=$(gh run list --commit "$HEAD_SHA" --event pull_request -L 100 \
  --json databaseId -q 'map(.databaseId)') || RUNS_BEFORE='[]'
[ "$HEAD_MATCH" = 1 ] &&
  [ "$(gh pr view "$PR_NUMBER" --json headRefOid -q '.headRefOid')" = "$HEAD_SHA" ] &&
  bash "<skill-dir>/scripts/verify-gate.sh" check --head "$HEAD_SHA" --dir "$PR_TREE" &&
  gh pr ready "$PR_NUMBER" -R "$REPO"
FLIP=$?
echo "FLIP=$FLIP"
```

`FLIP` keeps the flip's own exit status, which the confirmation below reads, and the printed line
shows it even when the command as a whole exits with the confirmation's status. The two head
tests exit 1 when the PR's head on GitHub is not `HEAD_SHA`: the wait never saw it
match, or it moved since. Report the head GitHub returned and leave the PR a draft.
`verify-gate.sh check` exits 0 only when the record that ends 2.5.3 holds `pass`, `base-fail`
(the same failures on the base, printed as one line for the report), or `skipped`, when `--skip`
removed `verify` or `pre_ready` disabled it, for exactly `HEAD_SHA`; exit 3 is a recorded failure
and exit 2 a missing or unreadable result.
The `&&` keeps the refusal and the flip in one command, so a refused check cannot be followed by
the flip. `gh pr ready` takes no expected head, so a push landing between the last head read and
the flip is not caught. The `&&` does not cover the cloud-session routes below: before either, run
everything before `gh pr ready` above as its own preceding command, and flip only on exit 0.

In a cloud session `gh pr ready` fails, because the flip is a GraphQL mutation. The proxy's REST
route, guarded the same way:

```bash
[ "$HEAD_MATCH" = 1 ] &&
  [ "$(gh pr view "$PR_NUMBER" --json headRefOid -q '.headRefOid')" = "$HEAD_SHA" ] &&
  bash "<skill-dir>/scripts/verify-gate.sh" check --head "$HEAD_SHA" --dir "$PR_TREE" &&
  gh api --method POST "repos/$REPO/pulls/$PR_NUMBER/ccr/ready_for_review"
FLIP=$?
echo "FLIP=$FLIP"
```

Or the GitHub MCP `update_pull_request` call with `draft: false`. It is a tool call, so a shell
`&&` cannot cover it: run the head tests and `verify-gate.sh check` as their own preceding command
and make the call only on exit 0. Set `FLIP=0` for the confirmation only when the call succeeded,
else the preceding command's or the call's failure as a non-zero `FLIP`.

## Confirm a ready run

A new run id for the head after the flip shows a run started, not that it carries the ready
payload: a draft-payload run that registers late is also a new id, and it cancels the ready run
through the per-PR concurrency group. Define `ready_run_seen` first, always, since the toggle below
calls it (up to 120 s):

```bash
ready_run_seen() {
  bash "<skill-dir>/scripts/ready-wait.sh" ready-run --sha "$HEAD_SHA" --before "$RUNS_BEFORE"
}
```

When the wait above timed out (`FOUND=0`), the push's run had not registered when `RUNS_BEFORE` was
taken and a new id proves nothing: do not call `ready_run_seen` here, go straight to the toggle,
which starts a run after the draft one has registered. The block below, run right after the flip,
does that itself: with `FOUND=0` it returns 1 without calling `ready_run_seen`, otherwise it calls
it. It runs nothing when the flip refused (`FLIP` other than 0), so a refused flip never reaches
the toggle:

```bash
[ "$FLIP" = 0 ] && [ "${FOUND:-skipped}" != 0 ] && ready_run_seen
```

When `FLIP` is not 0, the PR is still a draft: report the refusal by that exit status and stop,
with no toggle. `gh pr ready --undo` exits 0 on a PR already in draft, so a toggle after a refused
flip would mark the PR ready past every check above. When `FLIP=0` and the block returns 1, toggle
once and wait again; a rerun replays the draft payload, so it does not help:

```bash
RUNS_BEFORE=$(gh run list --commit "$HEAD_SHA" --event pull_request -L 100 \
  --json databaseId -q 'map(.databaseId)') || RUNS_BEFORE='[]'
gh pr ready "$PR_NUMBER" -R "$REPO" --undo && gh pr ready "$PR_NUMBER" -R "$REPO" && ready_run_seen
```

Exit 0 after the toggle means a new run appeared; report it as "a new run appeared", never as a
confirmed ready run, and report the toggle either way. In a cloud session the toggle goes through
the same routes as the flip.
