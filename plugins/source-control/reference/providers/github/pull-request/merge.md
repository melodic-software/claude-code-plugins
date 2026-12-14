# GitHub: pull-request merge

The GitHub commands behind the pull-request skill's
[merge phase](../../../../skills/pull-request/reference/merge.md). The phase owns every condition,
hold and ordering; this file holds the commands and the GitHub and `gh` facts behind them.

`<owner>/<repo>` is the repository
`bash "<skill-dir>/scripts/target-repo.sh" --dir "<checkout>"` prints, `<checkout>` being the
checkout of the PR's repository the session works on, as
[ready-for-review 2.5.3](../../../../skills/pull-request/reference/ready-for-review.md), "2.5.3 Review and verify the updated head"
defines it. Every command below names it, so none depends on the shell's directory. On a
triangular flow (the branch pushed to a fork, the PR opened on its upstream base), the script
resolves the checkout to the fork, so the base repository takes its place, named explicitly, as in
[create's triangular flow](create.md#open-the-pr-from-an-out-of-tree-orchestrator): the PR's
target, not the push destination.

Run every block below that waits (a `sleep` loop) in the background, with the Bash tool's
`run_in_background` or under the Monitor tool, never in the foreground; the
[API budget](../README.md#api-budget) sets the 90 s floor.

## Contents

- [Re-check checks and comments before merge](#re-check-checks-and-comments-before-merge)
- [Stale-base guard](#stale-base-guard)
- [Behind-branch exceptions](#behind-branch-exceptions)
- [Check merge readiness](#check-merge-readiness)
- [Wait for a known merge state](#wait-for-a-known-merge-state)
- [Merge command](#merge-command)
- [Squash merge in a regular checkout](#squash-merge-in-a-regular-checkout)
- [Squash merge in a linked worktree](#squash-merge-in-a-linked-worktree)
- [Async merge API](#async-merge-api)
- [Merge after AI review](#merge-after-ai-review)
- [Confirm queue entry](#confirm-queue-entry)
- [Latest run on the default branch](#latest-run-on-the-default-branch)
- [Delete the event subscriptions of merged and closed PRs](#delete-the-event-subscriptions-of-merged-and-closed-prs)

## Re-check checks and comments before merge

```bash
# 1. Re-check all check runs for any state changes
gh pr checks <pr_number> -R <owner>/<repo> --json name,state,bucket

# 2. Re-check for new comments since monitoring completed (all 3 sources, paginated)
gh api --paginate "repos/<owner>/<repo>/pulls/<pr_number>/reviews?per_page=100" | jq -r '.[].user.login'
gh api --paginate "repos/<owner>/<repo>/pulls/<pr_number>/comments?per_page=100" | jq -r '.[].user.login'
gh api --paginate "repos/<owner>/<repo>/issues/<pr_number>/comments?per_page=100" | jq -r '.[].user.login'
```

## Stale-base guard

Read the head once and use that value for both the compare and `HEAD_SHA`, so the pinned head is
the one the compare checked:

```bash
read -r MSS BASE HEAD_SHA <<<"$(gh pr view <pr_number> -R <owner>/<repo> --json mergeStateStatus,baseRefName,headRefOid \
  --jq '"\(.mergeStateStatus) \(.baseRefName) \(.headRefOid)"')"
echo "mergeStateStatus: $MSS"
gh api "repos/<owner>/<repo>/compare/$BASE...$HEAD_SHA"
```

When GraphQL is refused, read `.base.ref` and `.head.sha` from one
`gh api "repos/<owner>/<repo>/pulls/<pr_number>"` call instead.

The forge's merge of the base into a behind branch is the
[pinned update](ready-for-review.md#refresh-the-base-with-a-merge).

## Behind-branch exceptions

A base uses a merge queue when its branch rules carry a `merge_queue` rule; skip the update there:

```bash
gh api --paginate --slurp "repos/<owner>/<repo>/rules/branches/$BASE" \
  | jq -e 'add | any(.[]; .type == "merge_queue")' >/dev/null && echo 'merge queue: skip the update'
```

A dependency manager's PR names its app as the author, spelled by source:
`gh pr view` and `gh pr list` print `app/dependabot`, and REST `.user.login` prints
`dependabot[bot]`. Match either form, as `is_dependency_author` in the babysit-prs engine does:

```bash
gh pr view <pr_number> -R <owner>/<repo> --json author --jq .author.login
```

For Dependabot, request the rebase with a comment, never `gh pr update-branch` or a push:

```bash
gh pr comment <pr_number> -R <owner>/<repo> --body '@dependabot rebase'
```

When the only foreign commits are merges of the base, comment `@dependabot recreate` instead;
any other foreign commit is someone's work that a recreate would discard, so leave the PR to a
person. Pointer: [Dependabot pull request comment commands](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-pull-request-comment-commands#commands-for-dependabot-pull-requests).

For another manager, use its own documented rebase trigger.

- **Pointer**: what a queue tests, under
  [about merge queues](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue#about-merge-queues);
  why extra commits are off limits, under
  [allowing Dependabot to rebase and force push over extra commits](https://docs.github.com/en/code-security/dependabot/working-with-dependabot/managing-pull-requests-for-dependency-updates#allowing-dependabot-to-rebase-and-force-push-over-extra-commits);
  the comment commands, under
  [managing Dependabot pull requests with comment commands](https://docs.github.com/en/code-security/dependabot/working-with-dependabot/managing-pull-requests-for-dependency-updates#managing-dependabot-pull-requests-with-comment-commands);
  the author spellings, from a probe of Dependabot PR melodic-software/claude-code-plugins#7492
  with `gh pr view 7492 --json author` and `gh api repos/<owner>/<repo>/pulls/7492 --jq .user.login`.
- **As of**: 2026-10-16
- **Recheck trigger**: the merge-queue section changing what a queue tests, either Dependabot
  section changing how it treats extra commits or renaming the rebase comment command, or a `gh`
  release changing how it prints a bot author.

## Check merge readiness

The mechanical merge conditions are read by `merge-readiness.sh`, the script the guardrails merge
guard also runs, so the two cannot judge a merge differently: hold labels in any case, unresolved
review threads (every page, over GraphQL or, where GraphQL is refused, the Claude Code cloud
route), a reviewer whose latest review requests changes, failed and pending checks, the
workflow-file exemption, and the pr-verify verdict. Its header lists each condition and how it is
read.

```bash
REPO=$(bash "<skill-dir>/scripts/target-repo.sh" --dir "<checkout>") || exit 1
: "${HEAD_SHA:?set HEAD_SHA in 4.1 step 2}"
bash "<skill-dir>/scripts/merge-readiness.sh" "$REPO" <pr_number> --head "$HEAD_SHA"
```

Add `--auto` when the merge will be an auto-merge or merge-queue request, which waits for pending
checks. The first line of the output is the verdict:

- `READY` (exit 0): every mechanical condition holds. Each `NOTICE:` line after it goes in the
  merge report: a failed check the workflow-file exemption covers, or no pr-verify verdict at the
  head 30 minutes after its last check finished.
- `BLOCKED no-verify-pass` (exit 1): pr-verify judges this PR and has not passed this head yet,
  or has, and `CI Status`, failed only on its hold for that pass, has not re-run on it yet.
  Run the check again every 90 seconds; the script itself ends the wait 30 minutes after the
  head's last check finished.
- `BLOCKED <kind>` (exit 1), any other kind (`hold-label`, `not-ready`, `head-moved`, `closed`,
  `verify-fail`): a hold, reported with the lines after it.
- `UNCHECKED:` (exit 3): a read failed, a hold reported with its reason.

A failed check clears only by passing or through the guardrails `merge_guard_ignored_checks`
setting. The script reads the operator's guardrails entry from their settings files
(`merge-guard-option.mjs`), the value Claude Code hands the merge guard, and otherwise applies the
option's default (`github-actions:Merge,github-actions:merge`); a settings file it cannot read is
`UNCHECKED`, and so is a machine without `node`. An entry
`<app slug>:<check name>@<owner>/<repo>:<base branch>` ignores that check only on a pull request
into that base of that repository, the same rule the merge guard applies. On a triangular flow,
name the base repository in place of `$REPO`, as the top of this file says.

## Wait for a known merge state

GitHub reports `mergeStateStatus` as `UNKNOWN` while it recomputes it after a push or a ready flip,
and `gh pr merge` on a merge-queue base run then arms auto-merge instead of enqueueing. Poll at the
pinned head over REST, at the [API budget](../README.md#api-budget)'s 90 s, while it reads
`unknown`; go on only on `clean`:

```bash
: "${HEAD_SHA:?set HEAD_SHA in 4.1 step 2}"
for _ in $(seq 5); do
  S=$(gh api "repos/<owner>/<repo>/pulls/<pr_number>" \
    --jq "if .head.sha == \"$HEAD_SHA\" then .mergeable_state else \"head_moved\" end") || exit 1
  [ "$S" = unknown ] || break
  sleep 90
done
[ "$S" = clean ] || { echo "PR reads ${S:-nothing} at the pinned head, not clean: hold" >&2; exit 1; }
```

`mergeable_state` is the REST form of GraphQL's `mergeStateStatus`, lowercased:
[MergeStateStatus enum](https://docs.github.com/graphql/reference/enums#mergestatestatus).

## Merge command

Merge with `gh pr merge <pr_number> -R <owner>/<repo>` plus the flags the repository needs:
`--squash` for a squash merge (none behind a merge queue, where the queue sets the strategy),
`--auto` on a merge-queue or auto-merge base, and `--admin` only where a required code-owner review
blocks an otherwise ready merge and the consumer's own policy allows an admin merge for that
repository. Never pass `--admin` on a merge-queue base: `gh pr merge --admin` merges past the
queue, so the merged tree never ran the merge-group checks; arm `--auto` pinned with
`--match-head-commit` instead. An immediate merge, admin or not, runs as one command that first
confirms the required checks passed:
`gh pr checks <pr_number> -R <owner>/<repo> --required && gh pr merge <pr_number> -R <owner>/<repo> <flags>`,
where `<flags>` are the flags above (`--squash`, `--admin`), so the command and its output show in
the transcript that the required checks passed, the evidence an auto-mode merge rule asks for when
it evaluates a merge. When `gh pr checks` stops the command, the merge did not run:

- exit 8, a required check still pending: wait, then rerun the same command;
- output reporting no required checks: the base requires none, so hold the merge and report it,
  since the merge rule needs that evidence; never drop the prefix or retry in another shape;
- a failing required check: a refused merge, reported as below.

An `--auto` arm and a merge-queue enqueue take no such prefix: both are meant to be placed before
the checks finish, while `gh pr checks` still exits 8. Write a merge-queue enqueue as an arm,
`gh pr merge <pr_number> -R <owner>/<repo> --auto --match-head-commit <sha>`; a bare enqueue with
neither `--auto` nor the checks prefix is the form auto-mode merge rules refuse. Exit codes:
[gh pr checks](https://cli.github.com/manual/gh_pr_checks). Write the PR number and `-R <owner>/<repo>` literally, never as a
variable, command substitution or loop: the guardrails merge guard reads the target from them and
blocks a merge whose target it cannot resolve. `--match-head-commit <sha>`, with the sha written
literally, makes GitHub refuse the merge if the head moved. It is optional for an immediate merge
and required with `--auto`, so auto-merge is armed only on the head the session reviewed. The pin
does not hold after arming: a push by anyone with write access keeps auto-merge armed, and where the
AI review checks are not required checks the new head can merge on `CI Status` alone, so an armed
auto-merge is reported, as [confirm queue entry](#confirm-queue-entry) does. Before
pushing to a PR with auto-merge armed, disarm it with
`gh pr merge <pr_number> -R <owner>/<repo> --disable-auto`, and re-arm it only after the reviews
pass on the new head. Making the AI review checks required in rulesets is tracked in
[melodic-software/github-iac#734](https://github.com/melodic-software/github-iac/issues/734).

GitHub's rulesets and required checks, and the guardrails merge guard, are the merge gate. A merge
that GitHub or the permission layer refuses is reported with its error text, and the session moves
on to other work: never hand the user the command to run, and never retry the merge in another
shape.

## Squash merge in a regular checkout

```bash
gh pr checks <pr_number> -R <owner>/<repo> --required && gh pr merge <pr_number> -R <owner>/<repo> --squash --delete-branch
```

## Squash merge in a linked worktree

Omit `--delete-branch`: on older gh it tries to check out the default branch locally, which fails
while another worktree holds it, and exits 1 even though the merge succeeded.

```bash
gh pr checks <pr_number> -R <owner>/<repo> --required && gh pr merge <pr_number> -R <owner>/<repo> --squash
```

Then, as its own command, delete the remote head branch once the PR reads `MERGED`:

```bash
if [ "$(gh pr view <pr_number> -R <owner>/<repo> --json state -q .state)" = MERGED ]; then
  REMOTE=$(bash "<skill-dir>/scripts/resolve-remote.sh" --push --dir "<checkout>" '<branch>') && git -C "<checkout>" push "$REMOTE" --delete --end-of-options '<branch>'
else
  echo 'PR not merged yet (merge queue or auto-merge); delete the head branch once it reads MERGED' >&2
fi
```

Verified 2026-09-29 against [cli/cli#14007](https://github.com/cli/cli/pull/14007), which ships in
gh 2.99.0 and makes `gh pr merge --delete-branch` skip the local delete when the head is checked out
in the current linked worktree; earlier gh, such as 2.98.0, fails as described. Recheck when the
minimum gh this plugin supports is 2.99.0 or later, at which point the split is no longer needed.

## Async merge API

`gh pr merge` and `gh pr view` run over GraphQL; the async merge API is REST. `gh` has no command
for it yet, so call it with `gh api`, pinned to the head verified before merge and never with
`bypass_rules` true:

```bash
: "${HEAD_SHA:?set HEAD_SHA in 4.1 step 2}"
gh pr checks <pr_number> -R <owner>/<repo> --required && gh api -X PUT "repos/<owner>/<repo>/pulls/<pr_number>/merge-async" -f sha="$HEAD_SHA" -f merge_action=direct_merge -f merge_method=squash -F bypass_rules=false
```

For a merge queue send `-f merge_action=merge_queue`, drop `merge_method` and the
`gh pr checks` prefix (an enqueue, per the [merge command](#merge-command)). Take the request
`uuid` from the response. A 409 response carries the `uuid` of a request already pending for the
PR, perhaps from an earlier run: poll that one and send no other request while it is pending, so
there is one result to poll. Poll
`gh api "repos/<owner>/<repo>/pulls/<pr_number>/merge-async/<uuid>" --jq .status` every 90 s until
it reads one of the end statuses this procedure stops on: `merged`, `enqueued` or `failed`.

- **Pointer**: when you need a request field, a response code or a status, fetch
  [merge a pull request asynchronously](https://docs.github.com/rest/pulls/pulls?apiVersion=2026-03-10#merge-a-pull-request-asynchronously)
  live.
- **As of**: 2026-10-02
- **Recheck trigger**: a `gh` release adds a command for the async merge API, or that section
  changes a field or status.

## Merge after AI review

The owners an agent may merge for and the AI review check names come from the
`unattended_merge_owners` and `review_lane_checks` settings, which
`babysit_merge_settings.py` reads from the operator's own user or managed settings, never from the
repository: unset, the script names no owner and no check, so it always holds.

```bash
REPO=$(bash "<skill-dir>/scripts/target-repo.sh" --dir "<checkout>" --write) || exit 1
SETTINGS=$(python3 "<skill-dir>/../babysit-prs/scripts/babysit_merge_settings.py" show) || exit 1
jq -e --arg o "${REPO%%/*}" 'any(.unattended_merge_owners[]; ascii_downcase == ($o | ascii_downcase))' \
  <<<"$SETTINGS" >/dev/null \
  || { echo "the unattended_merge_owners setting does not name ${REPO%%/*}: wait for the user" >&2; exit 1; }
: "${HEAD_SHA:?set HEAD_SHA in 4.1 step 2}"
RULES=$(gh api --paginate --slurp "repos/$REPO/rules/branches/<baseRefName>" | jq 'add')
jq -e 'any(.[]; .type == "required_status_checks"
  and any(.parameters.required_status_checks[]; .context | IN("CI Status", "ci-status")))' <<<"$RULES" >/dev/null \
  || { echo 'base ruleset requires neither CI Status nor ci-status: wait for the user' >&2; exit 1; }
RUNS=$(gh api --paginate --slurp "repos/$REPO/commits/$HEAD_SHA/check-runs?per_page=100")
jq -e --argjson s "$SETTINGS" '[.[].check_runs[]] as $r
  | def lane($l): ($s.review_lane_checks[$l] | .status + .merge | unique) as $names
      | [$r[] | select(.name | IN($names[]))]
      | length > 0 and all(.status == "completed" and .conclusion == "success");
  ($r | length) == .[0].total_count
  and lane("claude-review") and lane("claude-security-review")' <<<"$RUNS" >/dev/null \
  || { echo 'AI review not complete on the pinned head: hold' >&2; exit 1; }
for _ in $(seq 5); do
  S=$(gh api "repos/$REPO/pulls/<pr_number>" \
    --jq "if .head.sha == \"$HEAD_SHA\" then .mergeable_state else \"head_moved\" end") || exit 1
  [ "$S" = unknown ] || break
  sleep 90
done
[ "$S" = clean ] || { echo "PR reads ${S:-nothing} at the pinned head, not clean: hold" >&2; exit 1; }
MODE=squash
jq -e 'any(.[]; .type == "merge_queue")' <<<"$RULES" >/dev/null && MODE=queue
echo "merge-ready $HEAD_SHA $MODE"
```

On a triangular flow, replace its first line with the base repository named explicitly,
`REPO="<base-owner>/<repo>"`, as the top of this file says.

The script does not merge. After `merge-ready <sha> <queue|squash>`, run the
[merge command](#merge-command) as its own Bash command with the PR number and repository written
in: `--squash` when the script printed `squash`; when it printed `queue`, no strategy flag and
`--auto --match-head-commit` with the printed sha, so the enqueue is an arm pinned to the head the
script checked. To pin an immediate squash merge the same way, add `--match-head-commit` with the
printed sha; with `--auto` the pin is required.

Behind a merge queue `gh pr merge` should enqueue and return; had required checks not passed it
would arm auto-merge instead. It has also been seen to return with a `CLEAN` PR left out of the
queue, so [confirm queue entry](#confirm-queue-entry) before the wait.

### Wait on the merge queue

Run it in the background (the Bash tool's `run_in_background`). It waits on the PR's event
stream, reads the PR's state and `isInMergeQueue` over GraphQL when the stream attaches and after
each event, and re-attaches every 600 s, so the read after each attach sees the PR leave the queue,
which sends no event. Without Event Streams it reads every 90 s. It prints `merged` and exits 0
once the PR reads `MERGED`; any state other than open and queued, or a failed read, exits 1 with
that state:

```bash
REPO=$(bash "<skill-dir>/scripts/target-repo.sh" --dir "<checkout>") || exit 1
export GH_REPO="$REPO"
bash "<skill-dir>/scripts/ready-wait.sh" queue --pr <pr_number>
```

On a triangular flow, replace the first line with the base repository named explicitly, as the
top of this file says.

- **Pointer**: how `gh pr merge` behaves on a merge-queue base, what `--admin` and
  `--match-head-commit` do: `gh pr merge --help` (gh 2.106.1: "To bypass a merge queue and merge
  directly, pass the `--admin` flag") and [gh pr merge](https://cli.github.com/manual/gh_pr_merge);
  who keeps auto-merge armed by pushing:
  [About auto-merge](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/incorporating-changes-from-a-pull-request/automatically-merging-a-pull-request#about-auto-merge)
  (read 2026-10-21); `isInMergeQueue`:
  [GraphQL PullRequest object](https://docs.github.com/graphql/reference/objects#pullrequest); the
  event types, none of which covers a queue entry or removal:
  [using GitHub Event Streams](https://docs.github.com/en/integrations/how-tos/using-github-event-streams)
  (read 2026-12-13).
- **As of**: 2026-12-13, gh 2.106.1; About auto-merge 2026-10-21
- **Recheck trigger**: a gh release that changes `gh pr merge` flags or merge-queue handling, a
  rename of the AI review lanes' check names, Event Streams adding a merge-queue event, or About
  auto-merge changing whether a push keeps auto-merge armed.

## Confirm queue entry

Read the PR's queue state. The script prints `merged`, `queued` or `enqueue <node id>`, or exits 1
with the hold:

```bash
: "${HEAD_SHA:?set HEAD_SHA in 4.1 step 2}"
for _ in $(seq 5); do
  [ "$(gh api "repos/<owner>/<repo>/pulls/<pr_number>" --jq .mergeable_state)" = unknown ] || break
  sleep 90
done
PR=$(gh api graphql -F owner='<owner>' -F name='<repo>' -F number=<pr_number> -f query='
  query($owner: String!, $name: String!, $number: Int!) {
    repository(owner: $owner, name: $name) { pullRequest(number: $number) {
      id state isInMergeQueue mergeStateStatus headRefOid autoMergeRequest { enabledAt } } } }' \
  --jq '.data.repository.pullRequest') || exit 1
AUTO=$(jq -r '.autoMergeRequest != null' <<<"$PR")
[ "$AUTO" = true ] && echo 'auto-merge is armed on this PR; report it' >&2
hold() {
  echo "$1" >&2
  [ "$AUTO" = true ] && echo 'auto-merge is still armed: a later push could merge on ci-status alone.
The user may disarm it with: gh pr merge <pr_number> -R <owner>/<repo> --disable-auto' >&2
  exit 1
}
case "$(jq -r '"\(.state) \(.isInMergeQueue) \(.mergeStateStatus)"' <<<"$PR")" in
  MERGED*) echo 'merged' ;;
  'OPEN true '*)
    [ "$(jq -r .headRefOid <<<"$PR")" = "$HEAD_SHA" ] \
      || hold 'queued at a head other than the one pinned in 4.1: hold and report it'
    echo 'queued' ;;
  'OPEN false CLEAN')
    [ "$(jq -r .headRefOid <<<"$PR")" = "$HEAD_SHA" ] \
      || hold 'head moved since 4.1: hold and re-run readiness'
    echo "enqueue $(jq -r .id <<<"$PR")" ;;
  *) hold "not queued and not CLEAN ($(jq -c '{state,isInMergeQueue,mergeStateStatus}' <<<"$PR")): report it" ;;
esac
```

On `enqueue <node id>`, run the mutation as its own command, with the printed node id and the
`HEAD_SHA` value written in as literals, never a variable or command substitution: the guardrails
merge guard reads the PR from a literal `PR_...` id and blocks a merge-queue mutation whose PR it
cannot resolve. Never pass `jump: true`.

```bash
gh api graphql --silent -F id='<pr_node_id>' -F head='<head_sha>' -f query='
  mutation($id: ID!, $head: GitObjectID!) {
    enqueuePullRequest(input: {pullRequestId: $id, expectedHeadOid: $head}) {
      mergeQueueEntry { position } } }'
```

A non-zero exit is the refusal; its error text is the blocker. Then re-run the read: `queued` is
the result, and `enqueue` again means the mutation returned but the PR is not in the queue, a hold.

- **Pointer**: when you need how a PR is added to a queue, fetch
  [Adding a pull request to a merge queue](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/incorporating-changes-from-a-pull-request/merging-a-pull-request-with-a-merge-queue#adding-a-pull-request-to-a-merge-queue)
  live; when you need the mutation and its `expectedHeadOid` input, fetch
  [enqueuePullRequest](https://docs.github.com/graphql/reference/mutations#enqueuepullrequest) live.

## Latest run on the default branch

```bash
gh run list -R <owner>/<repo> --branch "$DEFAULT_BRANCH" --limit 1 --json conclusion,displayTitle \
  --jq '.[0] | "\(.conclusion): \(.displayTitle)"'
```

## Delete the event subscriptions of merged and closed PRs

List the account's subscriptions, in every repository, whose pull request reads `MERGED` or
`CLOSED`:

```bash
bash "<skill-dir>/scripts/terminal-pr-subscriptions.sh"
```

It deletes nothing and prints one subscription ID per line, from one `gh event subscription list`
read and one GraphQL read of each pull request's state. It never prints the subscription of an
open PR, of a resource other than a github.com pull request, or of a PR whose state did not read.
Since it covers every PR on the account, the next session that runs it also clears a PR merged
after its own session ended, such as a merge-queue run that handed back `queued`. A non-zero exit
means a read failed and nothing was printed: report its stderr line and go on, since every
subscription expires within 24 hours (`gh event subscription --help`).

Delete each ID it prints with its own literal command, one per call, never a loop, script or
variable, so the permission check sees each one:

```bash
gh event subscription delete <id>
```

Deleting stops only that subscription's events and frees a place under the account's subscription
limit.
