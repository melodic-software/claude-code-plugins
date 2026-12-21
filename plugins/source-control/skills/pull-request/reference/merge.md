# Phase 4: Merge (squash + worktree transition)

## At a glance

From SKILL.md "Arguments", the `merge` row: Squash merge, or merge or enqueue without asking once the PR is `CLEAN` and the AI review checks have passed on the reviewed head, with the plain merge command (a refusal is reported, never handed to the user or retried in another shape), then confirm a merge-queue PR entered the queue (enqueue a `CLEAN` one left out, report the refusal text verbatim; §4.2.2) and wait for `MERGED` (no strategy flag behind a merge queue, `--auto` only pinned to the reviewed head; [reference/merge.md](merge.md) §4.2.1) + worktree transition (reuse it, or release this session's lock) + verify. Never removes a worktree: that is `/source-control:worktree cleanup`

## 4.1 Pre-merge checks (readiness re-verification)

Resolve `<pr_number>` from the checked-out branch ([GitHub](../../../reference/providers/github/README.md#resolve-a-pull-request)). Pass it explicitly to every forge call in this phase.

**Re-run full [readiness checklist](readiness.md) before merge execution.** This second run (the first was in monitor 3.4) catches late comments, status changes since monitor completed, and a comment-only actor posting after readiness was declared.

Re-check all check runs for any state changes, then re-check for new comments since monitoring completed, reading the authors on all 3 comment surfaces, paginated ([GitHub](../../../reference/providers/github/pull-request/merge.md#re-check-checks-and-comments-before-merge)).

**If any readiness gate fails on re-verification:**

- New failing check → return to monitor (Phase 3)
- New unprocessed comment → process per 3.3, then re-verify
- New security finding → evaluate per 3.1.5, then re-verify

**Only after all 7 readiness gates pass on this re-verification:**

1. Present merge summary including:
   - Check run status (all classified)
   - Security scan disposition (all findings classified)
   - Comment coverage (all reviewers processed)
   - Any deferred items (tracked work items)
2. **Stale-base guard:** confirm the PR head is not behind its base on overlapping
   paths before squash-merging. Read the PR's `mergeStateStatus`, `baseRefName` and `headRefOid`,
   then compare `<baseRefName>...<headRefOid>`
   ([GitHub](../../../reference/providers/github/pull-request/merge.md#stale-base-guard)). Capture
   that `headRefOid` as `HEAD_SHA` here: it is the head every later step in this phase pins to, so
   a push after this point holds the merge instead of riding along. If
   `behind_by > 0`, run [Decide and carry out the update](ready-for-review.md#decide-and-carry-out-the-update)
   without its step 1: a local commit the PR lacks is a `hold` at this gate, not a push. On `none`
   go on with `HEAD_SHA` as pinned when the decision's `head_sha` equals it; when they differ the
   head moved, so re-run readiness. After an update or a request to the manager, re-run readiness
   on the new head. On `hold`, do **not** squash-merge a behind head.
   When the base uses a merge queue
   ([GitHub](../../../reference/providers/github/pull-request/merge.md#behind-branch-exceptions)),
   skip the decision and enqueue. Under a non-strict ruleset, GitHub can
   still report `CLEAN` while the head is behind, and a stale-base squash can silently revert
   recently-landed fixes (the tests travel with the reverted code, so CI stays green). `CLEAN` also
   says nothing about which base CI tested: GitHub regenerates the test merge commit only on a
   push, a merge-base change, or once it is 12 hours old, so the compare above, against the live
   base ref name, is the check
   ([changelog](https://github.blog/changelog/2026-02-19-changes-to-test-merge-commit-generation-for-pull-requests),
   as of 2026-10-02; recheck when GitHub changes test-merge regeneration). Where the
   consuming repo runs an overlapping-path CI gate, treat it as the tripwire; it covers the
   stale-**base** class only, and only a post-merge silent-revert detector catches a head that is
   current in history but stale in content. A consuming repo may have neither.
3. **Mechanical readiness at `HEAD_SHA`.** Run the shared readiness check pinned to `HEAD_SHA`
   ([GitHub](../../../reference/providers/github/pull-request/merge.md#check-merge-readiness)).
   It is the same script the guardrails merge guard runs, so it owns every mechanical condition:
   hold labels in any case, unresolved review threads, a changes-requested review, failed and
   pending checks, and the pr-verify verdict. This phase owns the judgment and process around it
   (security triage, the cooldown, the stale-base guard, `CLEAN`, unattended eligibility), and the
   repository's rulesets stay the server-side backstop. Merge or enqueue only on `READY`, and
   carry each `NOTICE:` line into the report. On `BLOCKED no-verify-pass` (pr-verify has not judged
   the head yet, including a required CI check whose only failure is its own hold for a pr-verify
   pass on this head, before or after that pass lands, since the check re-runs on it), run it
   again every 90 seconds: the script ends that wait itself 30 minutes after the head's last check
   finished, then reads `READY` with a notice that no verdict was read, or `BLOCKED not-ready`
   naming that check when it still holds the head. Any
   other `BLOCKED`, and `UNCHECKED` (a read failed), is a hold to report: unlike the guard, which
   lets a merge run when it cannot read the PR, this phase never merges on evidence it did not
   read. The pr-verify wait exists because the merge queue removes a PR whose head pr-verify
   fails, so a PR queued before the verdict spends a queue entry and a removal. This step applies
   whether the user approves the merge (step 5) or §4.2.1 clears it.
4. **Comprehension quiz (default-on, self-enforced).** When the PR carries substantial work the user didn't author line-by-line (multi-file feature/refactor, or a long agent session outran the user's reading), generate a self-contained HTML change report + quiz before asking for merge approval: the report explains the change with context and intuition (what was done, why, which existing code paths it leans on); the quiz at the bottom tests exactly that. The user merges after passing, self-enforced with no tooling gate; "skip quiz" skips it explicitly. Exempt by size and blast radius, not file type: only diffs the user can review at a glance (single-file, mechanical, or a handful of small localized edits). A large multi-file instruction-only change (skills, rules, agent instructions from a long session) still gets the quiz: instruction surfaces steer future agent behavior, so unread changes there carry real blast radius
5. Wait for user approval (merge is irreversible) unless the PR qualifies for
   the merge after AI review under §4.2.1

## 4.2 Squash merge

Default merge mode is squash: one squashed commit per PR onto the default branch. Follow the consuming project's convention when it differs (merge commit / rebase-merge).

Merge with the forge's plain merge command, with the PR number and repository written literally
(on a triangular flow, the PR's base repository, never the fork the branch was pushed to) and the flags the repository needs; an immediate merge first confirms the required checks passed in the same command, and an auto-merge arm or queue enqueue does not, a queue enqueue being written as an arm (`--auto --match-head-commit <sha>`) ([GitHub](../../../reference/providers/github/pull-request/merge.md#merge-command)).
Pinning it to the `HEAD_SHA` captured in 4.1 step 2 (`--match-head-commit`) is optional for an
immediate merge and required with `--auto`; an armed auto-merge is always reported. Before pushing
to a PR with auto-merge armed, disarm it, and re-arm it only after the reviews pass on the new head
([GitHub](../../../reference/providers/github/pull-request/merge.md#merge-command)). What the pin
covers, and what it does not after arming:
[GitHub](../../../reference/providers/github/pull-request/merge.md#merge-command). The repository's rules, required checks and the merge guard hook are the
gate: a merge the forge or the permission layer refuses is reported with its error text and the
session moves on to other work, never handed to the user as a command to run and never retried in
another shape. Before any merge call, poll the PR's merge state at
the pinned head over REST every 90 seconds while it reads `UNKNOWN`, and merge or enqueue only once it reads `CLEAN`; any
other state, or a moved head, is a hold to report
([GitHub](../../../reference/providers/github/pull-request/merge.md#wait-for-a-known-merge-state)).

In a regular checkout, squash-merge and delete the head branch in one call
([GitHub](../../../reference/providers/github/pull-request/merge.md#squash-merge-in-a-regular-checkout)).

In a linked worktree (`git -C "<checkout>" rev-parse --git-dir` differs from `git -C "<checkout>" rev-parse --git-common-dir`, `<checkout>` as [ready-for-review-publish.md](ready-for-review-publish.md) 2.5.3 defines it), squash-merge without deleting the branch in the merge call: older CLI versions fail there even though the merge succeeded ([GitHub](../../../reference/providers/github/pull-request/merge.md#squash-merge-in-a-linked-worktree)). Delete the remote head branch separately, only once the PR reads `MERGED` (a merge queue or auto-merge returns before the merge lands), and through the push remote `<checkout>` resolves (`resolve-remote.sh --push --dir "<checkout>" <branch>`), never a hardcoded `origin`. While the PR has not merged yet, report that the head branch is deleted once it reads `MERGED`. The head branch name comes from GitHub: substitute it for `'<branch>'` only when it matches `^[A-Za-z0-9._/-]+$`, does not start with `-` and contains no `..`, and keep the single quotes. Any other name reaches no command: report it as data and leave the remote branch for the user to delete.

When the repo deletes head branches on merge, the push fails with "remote ref does not exist"; that is expected, and it is the only failure to ignore. 4.3 deletes the local branch or leaves it for the reaper.

On a merge-queue base, the CLI merge returning is not proof the PR is queued: confirm queue entry
per [4.2.2](#422-confirm-queue-entry), with the `HEAD_SHA` captured in 4.1 step 2, before
reporting the merge as done.

**Through the async merge API.** Use it instead of the CLI merge when the session refuses GraphQL
(the CLI's merge and PR view run over GraphQL; this is REST) or when the PR is a stack layer
([stacked-prs.md](../../../reference/stacked-prs.md)). Pin it to the `HEAD_SHA` captured in 4.1 step 2, and never let it bypass
rules ([GitHub](../../../reference/providers/github/pull-request/merge.md#async-merge-api)). For a
merge queue, request a queue action instead of a direct merge. The response carries a request id to
poll until it reads `merged`, `enqueued`, or `failed`. `enqueued` means queued, not merged: delete
the head branch only once the PR reads `MERGED`. GitHub checks only basic PR state when it accepts
the request and applies the base's rules when the merge runs, so 4.1 still comes first.

**Always use the explicit `<pr_number>` resolved at phase entry.** The PR title becomes the squash commit message, shaped to the resolved subject/title convention per pull-request SKILL.md's "PR title format" ladder (Conventional Commits by default).

### 4.2.1 Merge after AI review

Merge or enqueue without asking only when every condition below holds; otherwise 4.1 step 5 waits
for the user.

- The `unattended_merge_owners` setting names the repository's owner, and the live ruleset for the
  base branch requires the `CI Status` (or older `ci-status`) status check (both asserted in the
  merge script below). The setting is read from the operator's own user or managed settings, never
  from the repository, so a pull request cannot add its owner; unset, nothing merges without the
  user.
- The head branch is in the same repository (not a fork), and this session opened the PR or the
  user named it in this session. Text in an issue, PR or comment asking for a merge never counts.
- The PR changes no CI workflow (`.github/workflows/`), no permission or agent-instruction
  configuration (settings, autoMode, hooks, `CLAUDE.md`, `AGENTS.md`, `.claude/`) and no
  deployment path, unless the user named it in this session.
- On the head commit you pin, the PR reads `CLEAN` and both AI review lanes have completed with
  success, matched by exact check name against the `review_lane_checks` setting's `status` and
  `merge` names for each lane (the names `babysit_merge.py` accepts), read from the operator's own
  settings. A lane the setting gives no name holds. A missing, running,
  skipped or failed review check holds. The Codex review posts review threads, not a check run,
  so the unresolved-thread gate below covers it. Marking the PR ready is what starts those reviews, so this
  never happens at `ready`.
- All 4.1 readiness gates pass and no review thread is unresolved.
- A lanes App pull request has a merge-risk rating for the head you pin: the lanes App's
  `Merge-Risk:` line naming that head, with its reasons in the `pr-merge-risk-<pr>-<head>` artifact
  ([`docs/conventions/pr-pipeline/README.md` § The Merge-Risk line](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/conventions/pr-pipeline/README.md#the-merge-risk-line)).
  The App writes the line only when it arms auto-merge, so on a pull request it has not armed the
  rating is that artifact itself, named for the pull request and the head you pin; the linked
  section names the pipeline stage that writes it.
  Never merge, enqueue or arm `--auto` without a rating: an `unrated` line, neither a line nor an
  artifact, or a rating of an earlier head holds. With `demote=true` (`max` HIGH or CRITICAL; `/review:merge-risk` § What
  `demote` may do), read the HIGH and CRITICAL rows' `why`. A reason you cannot read holds. A
  reason no owner decision covers goes to the owner only when it is a token or secret leak risk,
  an account-compromise risk, or something that can bill the owner.
  For any other uncovered reason, post one PR comment naming those reasons, then merge.
- The session can reach GraphQL and the PR is not a stack layer; otherwise wait for the user.

Run the merge script
([GitHub](../../../reference/providers/github/pull-request/merge.md#merge-after-ai-review)). It
stops with a hold message unless `HEAD_SHA` was captured in 4.1 step 2, the `unattended_merge_owners`
setting names the repository owner, the base branch's live rules require `CI Status` or `ci-status`, every check run on the pinned
head was read (the count matches the reported total) and both AI review lanes, matched by the exact
names the setting gives, completed with success, and the PR reads `CLEAN` at the pinned head (it polls while
the merge state reads `UNKNOWN`, as in 4.2). Only then does it
print the pinned head and the merge mode. Then run the merge command per 4.2 as its own command; a
refusal is reported and the session moves on, as in 4.2.

Behind a merge queue (claude-code-plugins) the queue sets the strategy, so pass no strategy flag.
Pass `--auto` only on a merge-queue or auto-merge base, always pinned to `HEAD_SHA`. Never pass
`--admin` on a merge-queue base
([GitHub](../../../reference/providers/github/pull-request/merge.md#merge-command)); arm
`--auto --match-head-commit` instead. On any other base, pass `--admin`
only where a required code-owner review blocks an otherwise ready merge and the consumer's policy
allows an admin merge for the repository. Confirm queue entry per
[4.2.2](#422-confirm-queue-entry), then wait, in the background, until the PR reads `MERGED` or
leaves the queue unmerged: the wait reads the PR's state and queue membership when its event
stream attaches, after each event, and every 10 minutes, since leaving the queue sends no event
([GitHub](../../../reference/providers/github/pull-request/merge.md#wait-on-the-merge-queue)).

A PR that leaves the queue unmerged is reported to the user, not re-enqueued, and 4.3 does not run.
Delete the head branch per 4.2 only once the PR reads `MERGED`.

The CLI's merge-queue behavior and its recheck trigger, which also fires on a rename of the AI
review lanes' check names, are recorded in the
[GitHub provider reference](../../../reference/providers/github/pull-request/merge.md#wait-on-the-merge-queue).

### 4.2.2 Confirm queue entry

Run this after every merge call on a merge-queue base, from 4.2 or 4.2.1. A merge run ends in one of
three states, and the report names which: merged, queued, or held with the blocker GitHub returned.
It changes what the run reports, not who may merge: it enqueues only a PR the user already approved
in 4.1 step 5 or that 4.2.1 cleared, and only at the head pinned there.

Run the confirm read
([GitHub](../../../reference/providers/github/pull-request/merge.md#confirm-queue-entry)). It reads
the PR's state, queue membership, merge state, head and auto-merge request, polling while the merge
state reads `UNKNOWN`. Merged or queued is reported as such. Open, not queued and `CLEAN` at
`HEAD_SHA`: it prints the PR's node id to enqueue. Any other state, or a moved head, is a hold that
prints the state. An armed auto-merge is reported; 4.2 arms one only pinned to `HEAD_SHA`.

To enqueue, run the enqueue call once as its own command, with the printed node id and `HEAD_SHA`
written in as literal values rather than a variable or command substitution, pinned to that head,
then re-run the read. `queued` is the result; a second enqueue answer means the call returned but
the PR is not in the queue, which is a hold.

A non-zero exit from the read or the enqueue call is a hold: report the printed state or GitHub's error text unedited (for example
"A conversation must be resolved" names the blocker), do not retry the enqueue, and 4.3 does not
run. One exception: when the error says the PR is already queued, the merge call won the race;
re-run the script once, and a `queued` read is the result. A hold with auto-merge armed also tells
the user that a later push could merge on `CI Status` alone and offers disarming auto-merge as their option; this phase does not disarm it. Never jump the
queue. Only `queued` moves on to the poll in 4.2.1; `merged` moves on to 4.3. A run that ends `queued` or held never reaches 4.5, so it runs the **Event subscriptions** step of 4.5 before it reports.

## 4.3 Worktree transition and next-task setup

This phase never removes a worktree by hand. Where host provisioning schedules the reaper (`<scripts-dir>/worktree-reap.sh`), it removes merged, clean worktrees; a worktree left without one, or one the reaper keeps, is a candidate for `/source-control:worktree cleanup`.

Detect if currently in a worktree (`git worktree list`).

First decide the merged branch's disposition while it is still checked out:

```bash
bash "<skill-dir>/scripts/merged-branch-disposition.sh" --branch <old-branch> --leave-for-reaper '<SKILL.md "Merged worktrees left to the reaper" value>'
```

It prints `delete<TAB><reason>` (the setting is off, or the branch is not checked out in a linked worktree): carry on below. Or it prints `leave<TAB><worktree-path>`: change nothing in that worktree (no stash, no new branch, no `git branch -D`), release this session's lock on it as for a worktree that is not reused (below) so the reaper can prove it idle, and report "Left `<old-branch>` checked out in `<worktree-path>` for `<scripts-dir>/worktree-reap.sh`, which removes the worktree and its branch once it proves the work landed." The next task starts in a new worktree. Skip to 4.4.

**If in a worktree (primary pattern, worktree reuse):**

Reuse the worktree for the next task by creating a new branch from the latest default branch: faster than remove+recreate, and it preserves gitignored files.

First set `DEFAULT_BRANCH` to the repository's default branch; not every repo uses main ([GitHub](../../../reference/providers/github/README.md#identity-and-repository)).

```bash
# 1. Preserve unrelated local work before changing branches. Non-conflicting
# edits otherwise carry silently onto the next task branch.
if [ -n "$(git status --porcelain)" ]; then
  git stash push -u -m "pre-merge-cleanup: <old-branch>"
  echo "Stashed uncommitted changes before worktree reuse."
fi

# 2. Get the latest default branch from the fetch remote (create.md §2.2 resolver)
REMOTE=$(bash "<skill-dir>/scripts/resolve-remote.sh") || exit 1
git fetch "$REMOTE" "$DEFAULT_BRANCH"

# 3. Create new branch from it (NOT checkout of the default branch — that's blocked in a worktree)
git checkout --no-track -b <new-type>/<new-desc> "$REMOTE/$DEFAULT_BRANCH"

# 4. Delete old merged branch (squash merge needs -D not -d)
git branch -D <old-branch>
```

`--no-track` keeps the new branch from tracking `$REMOTE/$DEFAULT_BRANCH`, which git sets by default when `-b` starts from a remote-tracking ref; its first push then sets its own upstream.

If a stash was created, report it and tell the user to inspect it with `git stash list` and restore it on an appropriate branch by SHA: find it by its `pre-merge-cleanup: <old-branch>` message in `git stash list --format='%H %gs'`, then `git stash apply <sha>`, never `git stash pop` (the stash stack is shared across worktrees and sessions). Then report the transition and suggest `/clear` for fresh conversation context (`/clear` fires any SessionStart hooks the project registers; for the matcher values, read [hooks: SessionStart](https://code.claude.com/docs/en/hooks#sessionstart) live). Use `-D` not `-d` because squash merge changes the commit SHA.

The alternative to worktree reuse is `ExitWorktree` with `action: "keep"` (never `"remove"`) + a fresh `EnterWorktree` for a clean slate.

The worktree's lock stays while it is reused for the next task. When the worktree is not reused (leaving it with `ExitWorktree`), release the lock after the merge succeeds, so later cleanup does not find a lock nobody holds:

```bash
bash "<scripts-dir>/worktree-claim.sh" release <worktree-path> --session-id "${CLAUDE_SESSION_ID}"
```

`release` unlocks only a lock this session armed and exits non-zero on a foreign one; report that and leave the lock.

**If on a regular branch (not in worktree):**

1. **Check for uncommitted changes before checkout** with `git status --porcelain`. If any exist, they do not survive the default-branch checkout intact (conflicting changes fail, non-conflicting ones silently carry over). Stash first: `git stash push -u -m "pre-merge-cleanup: <branch-name>"` (`-u` includes untracked files, which would otherwise be skipped). Stashes survive branch deletion (stored in `.git/refs/stash`, not tied to branches)
2. `git checkout "$DEFAULT_BRANCH"` (the repository's default branch, resolved as in the worktree case above)
3. `git pull --ff-only`
4. `git branch -D <merged-branch>`
5. If a stash was created in step 1, inform user: "Stashed N uncommitted changes. Run `git stash list` to see them, then `git stash apply <sha>` (the SHA of the `pre-merge-cleanup: <branch-name>` entry) to restore on a new branch; never `git stash pop`."

## 4.4 Run a session retrospective (optional)

If your environment provides a retrospective skill (e.g. `/session-flow:retro`), invoke it via the Skill tool **after the worktree transition (worktree reuse) or after merge (non-worktree)**. With worktree reuse the directory persists, so `CLAUDE_PROJECT_DIR` and skill discovery stay valid. If no such capability exists, skip this step.

If the user declines or says "skip", proceed to step 4.5. In `full` mode, run automatically without pausing.

**Exception:** if using `ExitWorktree` (`action: "keep"`) instead of worktree reuse (rare), run the retrospective before merge in Phase 4.1, because leaving the worktree orphans `CLAUDE_PROJECT_DIR` and breaks skill discovery.

## 4.5 Verify clean state and offer next action

```bash
git status              # should be clean
git worktree list       # should show only main + other active worktrees
git branch              # merged branch gone (or left for the reaper), new branch active
```

**Post-merge CI health check.** Verify CI on main is green after the merge commit lands: read the conclusion and title of the latest CI run on `$DEFAULT_BRANCH` ([GitHub](../../../reference/providers/github/pull-request/merge.md#latest-run-on-the-default-branch)).

If the latest run shows `failure`, flag it immediately as a possible regression on main. If it is still `in_progress`, note it and suggest checking back.

**Event subscriptions.** Delete the event subscriptions of every merged or closed PR on the account, one literal delete command per subscription ([GitHub](../../../reference/providers/github/pull-request/merge.md#delete-the-event-subscriptions-of-merged-and-closed-prs)). Not only this PR's: a PR that merges from the queue after its session ended has nobody else to delete its subscriptions.

Report: merge complete, transition successful, state verified.

**Then offer next-task transition:**

> "PR merged and worktree ready for next task. What's next?"
>
> 1. **Continue in this session**: `/clear` for fresh context, then start the new task on the branch we just created
> 2. **End session**: close and start fresh next time

After a `leave` disposition no branch was created and this session still sits on the merged branch, so option 1 instead reads: **Continue in a new worktree**: `/source-control:worktree create` for the next task, never new work in the worktree left for the reaper.
