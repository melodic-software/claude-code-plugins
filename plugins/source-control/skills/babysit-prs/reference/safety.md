# Safety Rules

## Contents

- [Companion spokes](#companion-spokes)
- [Role Boundaries](#role-boundaries)
- [Checkout And Push Invariants](#checkout-and-push-invariants)
- [Allowed Without Asking](#allowed-without-asking)
- [Stop And Ask](#stop-and-ask)
- [Verify Before Escalating Non-Convergence](#verify-before-escalating-non-convergence)
- [Two Gates, One Merge-Ready Authority](#two-gates-one-merge-ready-authority)
- [Review-Settle Hold](#review-settle-hold)

Use these rules before any mutating action, in every tier. Angle-bracket slots
(`<watched-owners>`, `<self-logins>`, `<merge-method>`) are filled from the
effective-configuration block in this skill's `SKILL.md`, which renders every key's resolved
value and its unset fallback.

## Companion spokes

| File | Covers |
| --- | --- |
| [safety-wrappers.md](safety-wrappers.md) | Guarded Mutation Wrappers: invocation form, flags, `--independent-resolver`, disposition evidence contract, multi-finding refusal, thread-pin pair rule, JSON parsing |
| [safety-merge-lanes.md](safety-merge-lanes.md) | Async Merge Path, merge queue, stacked PRs, lane-pinned merge authorization, merge lane no-auto-merge and AI review reruns, Security/P1 bright line, Autopilot Merge Tier enabled-path mechanics |
| [safety-unattended.md](safety-unattended.md) | Unattended Merge Path (`--unattended`), Harness Permission Layer (reachability prerequisite, pinned-command degradation), Never Do Automatically, Human Comments, Comment Policy |
| [diff-risk.md](diff-risk.md) | How the unattended path rates a change, and which reasons hold for a person |
| [platform-behavior.md](platform-behavior.md) | GitHub, git, `gh` and Python behavior that the scripts work around |

## Role Boundaries

- Every queue run must acquire, heartbeat, and finally release its queue lease through the lease
  helper (`orchestration.md`, Concurrency Guard). A single-PR run uses the matching worker lease
  instead.
- Before any PR-specific refresh, review trigger, local fix, worker assignment, or cleanup, the
  queue orchestrator must also acquire and hold that PR's worker lease. Pass its token to guarded
  mutation and cleanup helpers, heartbeat it through the work, clean only that PR's worktree, and
  release it only after the result is integrated.
- The orchestrator may discover PRs, classify state, request guarded branch refreshes
  (`freshness.md`), post one guarded review-trigger comment per head SHA (`review-trigger.md`,
  when that module is configured), spawn workers, push a dispatched conflict worker's verified
  resolution ([orchestration-workers.md](orchestration-workers.md#merge-conflict-resolution), Merge Conflict Resolution, the one push it owns), and report.
- A worker may only inspect and fix the single PR assigned to it.
- A worker must not refresh branches, post review triggers, merge, enable auto-merge, force-push,
  change GitHub settings, spawn more workers, or resolve any thread outside the constrained
  pre-push-outdated rule in [orchestration-workers.md](orchestration-workers.md#worker-contract)'s Worker Contract.
- If two workers would touch the same checkout, source-of-truth repo, or shared generated file,
  the orchestrator must sequence the work or ask the user.

## Checkout And Push Invariants

- Reuse an existing clean worktree for a PR rather than creating a second checkout. Reuse only
  when `git status --porcelain` is clean and its `HEAD` is the true PR head (the head assertion
  below), whether it is checked out on the PR branch or in detached HEAD because the branch is
  locked elsewhere; otherwise report it (`worktrees.md`).
- **Assigned-worktree head assertion.** Before any merge, edit, or push, resolve the assigned
  worktree's `HEAD` to a commit and assert it equals the true PR head as the forge reports it
  live ([GitHub](../../../reference/providers/github/babysit-prs/safety.md#true-pr-head-and-push-destination)) (authoritative for same-repo and fork PRs; equal to a freshly re-fetched
  `origin/<headRefName>` for a same-repo PR). This holds whether the worktree is on the PR branch,
  in **detached HEAD** (the branch is checked out in a sibling worktree, or lives in a foreign dev
  worktree outside `<worktree-root>`), or on a **stale local branch tip** behind the PR head. If
  `HEAD` differs from that head, **stop**. Never merge, edit, or push onto a stale tip: a naive
  `git merge origin/<baseRefName>` + push from a behind-head tip silently reverts the newest branch
  commit(s). Safety comes from this assertion, not from the assigned `HEAD` happening to match. The
  assertion is also on **identity, not just the commit**: a clean worktree whose tip merely equals
  `headRefOid` while checked out on some other local branch must not enter full mode. A fix committed
  there advances that unrelated branch while only the refspec push lands on the PR branch, leaving the
  other branch locally carrying this PR's work. Require the checkout to be on the PR branch or in
  detached HEAD (a coincidental same-tip match on another branch heals via the forge's PR checkout,
  [GitHub](../../../reference/providers/github/babysit-prs/safety.md#true-pr-head-and-push-destination)). The
  head-SHA re-check below covers the head moving *mid-work*; this assertion covers the moment
  the worktree is first assigned. **One codified exception:** the conflict-resolution push in
  [orchestration-workers.md](orchestration-workers.md#orchestrator-contract-the-push)'s Orchestrator Contract. There `HEAD` is by construction the local merge commit
  the conflict worker produced, which the live PR does not carry yet, so the assertion is checked
  one commit back: the merge commit must have exactly two parents, its **first parent** must equal
  the live `headRefOid` (re-checked immediately before the push), and its second parent the
  reported base. Every other condition of that contract still binds, and everywhere outside that
  push the assertion remains on `HEAD` itself.
- Re-check the PR head SHA immediately before editing and again immediately before pushing. Stop
  if it changed unexpectedly. Someone else moved the branch.
- **Refspec push to the PR's head, never branch checkout.** Do not
  depend on `git checkout <headRefName>` to reach the branch: when it is locked by a sibling
  worktree that command dead-ends (`fatal: '<branch>' is already used by worktree at ...`). Once
  the head assertion holds, push through pull-request's `push-branch.sh --dir <checkout> --pr <N>`
  and nothing else: it pushes the checkout's `HEAD:refs/heads/<headRefName>`. Attended, with
  `sync_stale_base` on, it may first add one base-merge commit whose first parent is that asserted
  `HEAD`, or exit 4 on a conflict with nothing pushed, which stops the push like any refusal
  ([create.md](../../pull-request/reference/create.md) §2.4.1). Inside a lane (a
  `[bot]` login) it hands the push to `lane-push.sh --pr <N>` as the target's
  `merge.agent-identity` (the loop-lane convention's "Lane write identity"), which reads the PR's
  head repository and branch from the forge and pushes to `https://github.com/<owner>/<repo>.git`,
  a URL it builds itself: no remote name, `pushRemote`, `pushurl`, `insteadOf` rewrite or global
  git config is consulted, so a remote the PR checkout pointed at the base repository, another
  host or SSH cannot misdirect the push or write a same-named branch on base. An attended run
  takes the operator's own path: the resolved push remote, with the operator's hooks and
  credentials, refused unless every push URL is the PR's head repository on its forge host. A cross-repo head's OWNER must
  still be within `<watched-owners>`, else read-only (Stop And Ask, below): an external-fork head
  with maintainer edits enabled must not receive a push just because it is reachable. Because
  `HEAD` equaled the PR head and you only added commits on top, this push is a fast-forward; never
  `--force` or `--force-with-lease`. A rejected
  non-fast-forward push means the assertion no longer holds. Re-fetch and stop, never force past it.
  (An external-fork head outside `<watched-owners>` remains the read-only stop-and-ask case below.)
- Honor `mutation_policy.branch_write_allowed`: never push, and never create a write-capable
  worker or refresh a PR head, when it is false.
- Never update the branch of a PR carrying the tracker's standards-sync role label
  (`standards-sync` unless the tracker binding's `config.role_labels` maps it, as
  `scripts/babysit_tracker_binding.py` reads it on the default branch: the `tracker` mapping of
  `docs/conventions/work-items.yaml`): the sync App
  is its only writer, and a merge commit from the base fails its managed-files guard, so the sync
  cannot re-arm. `refresh_pr_branch.py` refuses it, and the unattended enqueue skips its update
  from the base (`checkInputs.updateSkipped`) and enqueues as after a refused update. An
  unreadable label refuses the refresh and holds the enqueue.
- Never update a Dependabot head (a `dependabot/` branch Dependabot opened) from its base: the
  Dependabot merge tier's commit check refuses a merge of the base by anyone else, so Dependabot
  does the update. `refresh_pr_branch.py` and the unattended enqueue (only when the base changed a
  check input since the merge base) instead post one comment per base tip and hold the PR as
  `dependabot-rebase-requested`: `@dependabot rebase` when every commit is Dependabot's, or
  `@dependabot recreate` when the only other commits are base merges GitHub made. The unattended
  enqueue posts at most one an hour unless the head conflicts. A head carrying any other commit
  gets no comment and holds as `dependabot-branch-edited`: a recreate would discard it.
  - **Pointer**: the rebase and recreate commands, in
    [Dependabot pull request comment commands](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-pull-request-comment-commands#commands-for-dependabot-pull-requests); correlate with
    [allowing Dependabot to rebase over extra commits](https://docs.github.com/en/code-security/dependabot/working-with-dependabot/managing-pull-requests-for-dependency-updates#allowing-dependabot-to-rebase-and-force-push-over-extra-commits).
- Head-ref uniqueness guard: two open PRs sharing one head repository/branch is a stop-and-ask.
  Escalate, never guess which PR a push would update.
- Lease-protected removal: never remove a worktree without holding that PR's worker lease
  (`worktrees.md`).

## Allowed Without Asking

- Read PR metadata, review comments, checks, and Actions logs.
- Retry checks only when the failure is likely flaky, infrastructure-related, or already fixed by
  a new commit, and at most once per check at one PR head (the Flake Cap in `orchestration.md`).
  Record the rerun with `manage_feedback_ledger.py record-rerun --check-id <rerun-id>` before
  triggering it, naming the check only by its hex id: the hex right after `rerun_id=` at the start
  of that check's `failing check:` line in the snapshot. Copy only the id, never the GitHub name
  that follows it. When the ledger exits 4, the check
  already had its rerun at this head, so its failure is real: fix it or report it, never rerun it
  again.
- Edit, commit, and push to the PR branch only for clear branch-owned CI failures or actionable
  bot-review findings when the snapshot allows writes to the head repository, including
  bot-authored branches when needed for a CI fix.
- Have the orchestrator request one guarded default-merge refresh for a behind-base PR using its
  snapshotted head SHA and the held PR worker-lease token (`freshness.md`).
- Have the orchestrator post one guarded review-trigger comment per head SHA through the
  durable-state gate in `review-trigger.md`, when that module is configured, passing the held PR
  worker-lease token.
- Create or reuse an isolated per-PR worktree for local fixes.
- Prune worktrees exactly per `worktrees.md`: global prune only for unleased clean merged/closed
  worktrees from a queue run holding the queue lease; an open PR's clean worktree only with
  `--pr`, its matching `--lease-token`, and `--prune-open-clean` before releasing that worker
  lease.

## Stop And Ask

- A human submitted `CHANGES_REQUESTED`, used explicit blocking language, or left an unresolved
  inline thread (see [Human Comments](safety-unattended.md#human-comments)).
- A refresh, edit, commit, or push would write to an external-fork head outside
  `<watched-owners>`, even when maintainers are allowed to modify it. Read-only monitoring and a
  guarded review-trigger comment on the owned base repository remain allowed.
- The base repository is archived. Continue read-only monitoring, but ask the user before any
  repository lifecycle decision; GitHub mutations remain disabled.
- Feedback is ambiguous, product-level, architectural, or beyond the PR's stated scope.
- The failure appears unrelated to the branch.
- The fix belongs in an upstream source-of-truth repository (shared CI workflows, org-wide
  policy, a managed configuration sync) rather than the PR's own repo.
- The worktree is dirty, the head SHA changes while working, or permissions are missing,
  including a harness/runtime permission denial; see [Harness Permission Layer](safety-unattended.md#harness-permission-layer) for how to
  tell that apart from a script-level gate denial before deciding how to react.
- A merge conflict appears. In default (safe) mode this is always a stop: report it as a blocker
  and take no resolution action. In worker or autopilot mode only, a textual/mechanical conflict
  (formatting, adjacent unrelated changes, both sides adding different items to the same list) is
  not an automatic stop: hand it off to a dedicated, fresh conflict worker per
  [orchestration-workers.md](orchestration-workers.md#merge-conflict-resolution)'s Merge Conflict Resolution section, never resolved by the worker that
  discovered it mid-fix-round. The orchestrator never resolves a conflict dispatched to a conflict
  worker: it does not touch conflict markers or edit a resolution. (The safe tier's own inline
  handling of a simple conflict met while freshening a branch is separate and unaffected, per
  `loop.md` §5.1.2.) It does own the conflict worker's one outward step. After re-asserting the
  live head against the merge commit's first parent and re-running the affected-file verification
  itself, it performs the push, which the conflict worker never does (same section, Orchestrator
  Contract). In worker or
  autopilot, stop and ask only when that fresh conflict worker finds the conflict genuinely
  semantically ambiguous (both sides made incompatible design/behavioral decisions about the same
  logic, not just textually overlapping edits) or when the same conflict recurs across repeated
  resolution attempts.
- A change would alter secrets, branch protection, repo settings, GitHub Apps, runners, billing,
  or organization policy.
- A branch refresh returns `403` or `422`, conflicts, lacks permissions, remains unchanged, or
  would require rebasing or force-updating.
- Durable review-trigger state is missing or ambiguous, or the configured reviewer does not
  engage after the one request allowed for a head SHA (`review-trigger.md`).
- Whether to merge a green dependency-manager PR; dependency acceptance is human judgment in
  every tier (`feedback.md`; the invariant is stated in `SKILL.md`).

## Verify Before Escalating Non-Convergence

Before reporting a blocker as real, and before raising a "this PR is not converging," "should
rounds be capped," or "should we pause the loop" question to the user, re-query GitHub and read
the actual content of every currently-unresolved review thread on the PR(s) in question rather than
escalating on unresolved-thread count or round number alone. This section binds every escalation of
that shape regardless of which skill's escalation path carries it. A lane escalating through a
loop's own escalation contract is not outside it.

- Classify each unresolved thread: (a) a genuine duplicate: the same finding recurring after a
  fix that should have addressed it, real evidence of non-convergence; (b) a new, distinct,
  code/line-cited finding: expected depth on complex or security-sensitive logic, not churn; or
  (c) a self-inflicted finding: new and distinct, but against text this lane's own prior fix on
  this PR introduced. Provenance decides (c), never severity. <!-- contract-restatement-begin: D4.6-deferral-provenance -->
- Fix (c) like any other in-scope defect, but count it. It is never deferrable, because it is a
  defect this change is shipping (`<plugin-root>/reference/review-discipline.md`,
  D4.6). <!-- contract-restatement-end: D4.6-deferral-provenance --> A (b) finding follows D4.6's
  scope test, which places a small or medium fix and files and defers only a structural,
  urgent-but-cannot-land, or fix-blocked-on-research one. A second consecutive **advisory** round whose findings are *all* (c) means incremental
  patching is injecting defects about as fast as it removes them; that is the non-convergence
  signal a round count only approximates. The test is scoped to advisory rounds because those are
  the rounds the ledger records. A blocking-defect round in between neither counts nor resets it.
  It survives context rollover because the classification itself is durable, and two duties follow:
  - **Classify at record time on every advisory round, not only when an escalation is already
    being prepared.** This section's heading scopes when to *escalate*; the classification itself
    is a per-round duty, because a round that runs it only at escalation time has already lost the
    history the tripwire consumes. Run the (a)/(b)/(c) taxonomy over the round's findings before
    recording it, and pass one `--finding-class` per finding to `manage_feedback_ledger.py
    record-advisory-round` (`feedback.md`); the helper refuses an unclassified round, so no silent
    path leaves the tripwire nothing to read. Also stamp the literal marker `(class (a))`, `(class
    (b))`, or `(class (c))` beside the disposition in the D5 reply row for every finding
    classified. The canonical D5 vocabulary (VALID/INCORRECT/UNCERTAIN) does not carry this
    taxonomy, and the markers are what let a human reading the PR check the ledger's arithmetic
    against the threads themselves.
  - **Read the verdict; never re-derive it.** One computation, two reads, and they answer
    different questions. The snapshot's `advisory_fix_rounds.non_convergence_tripwire`, `armed`
    plus the `basis` it was decided on, covers the rounds already recorded, so at round start it
    reports whether the lane arrived here already non-converging. The **decisive** read for the
    round about to be dispatched is the verdict `record-advisory-round` returns once this round's
    own classes are recorded: that is what answers "is this round all-(c) after an all-(c)
    predecessor", and it is why the classification is recorded before the fix is dispatched rather
    than after it. Either read is a field a fresh worker with no prior context can just read,
    instead of reconstructing the previous round's composition from GitHub threads. A round
    recorded before per-finding classes were persisted reads as UNKNOWN, not (a)/(b), and the
    tripwire **fails closed** on it: a current all-(c) round following an UNKNOWN round arms, and
    the escalation says so rather than silently resetting the count. Armed means change method
    rather than stopping: rewrite the contested section whole in one commit, or report it for a
    human decision. It is never a license to ship a known defect.
- Escalate a bounding/cap-policy question only when verification shows (a), a second consecutive
  all-(c) advisory round, or a finding that is structurally impossible to resolve (the check
  itself is external or non-deterministic). If every unresolved thread is (b) or (c) and each is
  individually fixable, a mechanical fix or a clearly-scoped judgment call, fix directly
  instead. A high round count alone is not evidence of non-convergence.
- This verification is required even when a sub-agent, advisor, or other second opinion reads
  round-count or metadata as a non-convergence pattern. That read is a hypothesis to test
  against actual thread content, never a conclusion to act on or escalate over.
- See the Fix-Round Cap in `orchestration.md` for the mechanical cap this verification gates.

## Two Gates, One Merge-Ready Authority

Two different scripts produce a verdict that is easy to call "readiness".
They answer different questions and are not interchangeable:

| Script | Question it answers | What it never checks |
| --- | --- | --- |
| `<plugin-root>/scripts/babysit-readiness-gate.sh`, the **finding-classification gate** | Did this iteration individually classify every source finding, and, when one is passed with `--checklist`, is that checklist complete? | Branch rules, review decision, unresolved threads, required checks, head match. Nothing about GitHub's merge state |
| `source-control-babysit-merge`, the **merge gate** | May this PR be merged right now under the plugin's full merge policy, where GitHub's own mergeability *and* the plugin's policy both hold? | Nothing about finding decomposition |

`ready` is the plugin's **merge-policy** verdict, not a readout of GitHub's mergeability alone.
`babysit_merge.py` appends its own policy blockers after the GitHub-derived ones: a
dependency-manager author is held in every tier without `--allow-dependency`, a PR on an
unprotected base is held without `--allow-unprotected` (a self author is exempt only when that base
is the repository's default branch), and an enabled autopilot merge
tier adds that tier's own criteria. So `ready: false` can mean "GitHub would merge this; the plugin
will not." Read the `blockers` list to tell the two apart, and never restate a plugin policy hold
as a GitHub restriction. That mislabel is the same terminology ambiguity this section exists to
remove.

**Only the merge gate's `ready` field determines merge-readiness.** Any `MERGE-READY` claim,
whether a human-facing report, a worker's return, or an autonomous merge decision, must cite a
merge-gate run whose `ready` is `true`, never `READINESS_OK` from the finding-classification
gate and never an agent's own reading of the PR. A PR can pass the classification gate and still
be unmergeable: the classification gate is blind to, for example, a `required_review_thread_resolution`
ruleset plus deliberately-open review threads, which blocks merge mechanically regardless of
severity or whether a human already replied.

The classification gate is a **pre-gate**, not a weaker merge gate: it must pass before an
iteration reports at all, and passing it says only that the findings were decomposed. Both gates
must be satisfied before a PR is called merge-ready, and only the merge gate can say so.

"Both gates satisfied" binds the decomposition claim, not a mandatory second script run on every
path. The classification gate blocks on `findings > 0` with `classified < findings` (or an
unticked `--checklist`), so it constrains any iteration that actually processed findings. The
orchestrator's direct zero-blocker path, a non-draft PR the engine snapshot reports with zero
blockers *and* no untriaged material feedback (`SKILL.md`, "Fan out"), goes straight to a
merge-gate check without a worker, and so without the worker's per-PR iteration
classification-gate run (`SKILL.md`, Steps A–F). What keeps that path from
producing a false `MERGE-READY` is the `untriaged_material` exclusion in
`pr_clean_ready_for_direct_gate` (`scripts/babysit_delta.py`): the merge gate never inspects finding
content, so a PR carrying an undisposed material bot finding is held out of the direct gate rather
than merged over it. That exclusion is *not* a guarantee the classification gate would pass there.
It counts severity markers across *all* comment bodies with no bot/human split, while
`collect_feedback` routes a top-level human comment or `COMMENTED` review carrying only a
`SUGGESTION`/`CRITICAL`/`IMPORTANT` marker into `feedback["human"]` (non-blocking, and not material
feedback), so such a PR can reach the direct gate while a classification-gate run would report
`READINESS_BLOCKED`. Nor does the exclusion by itself force a worker: a *new* material item does
(`unsuppressible_delta`, absent a refresh or foreign-activity hold), but an already-known,
still-undisposed one re-dispatches a worker only through `quiet_recheck_due`'s periodic fallback,
so such a PR may get neither a worker nor the direct gate that cycle. That path is gated on the engine's deterministic `needs_worker` delta, never
on an agent's own reading that a PR has nothing outstanding, and merge-readiness on it still comes
only from the merge gate's `ready` field.

The merge gate is Python, so the Python-free degrade (`loop.md`) cannot run it at all. That path
reports merge-readiness as **unchecked**. An unavailable merge gate is never grounds to promote
`READINESS_OK` into a merge-ready claim.

## Review-Settle Hold

`mergeStateStatus == CLEAN` is a statement about the *present*, and a reviewer that re-reviews on
push contradicts it for the few minutes its next round takes. GitHub reports the PR mergeable that
whole time, because the review does not exist yet and there is no unresolved thread to block on,
and a gate reading only mergeability merges past findings that land seconds later. A reviewer round can
land within a minute of the final commit and carry a regression the PR itself introduced.

The hold closes that window and is **dormant unless configured**: with
`babysit_review_bot_logins` and `babysit_review_settle_minutes` both set, the gate adds a policy
blocker while a configured reviewer still owes the **live head** a review and that head is younger
than the window. The pair is `userConfig`-only (`--review-bot-logins`, `--review-settle-minutes`):
a repository's default-branch declaration of either key is ignored with a note, because a listed
reviewer that a repository could add would clear the hold before the operator's reviewer reviewed.
Its shape, and why each part is that way:

- **A review of the live head clears it outright**, before the clock is consulted. The common case
  where the reviewer already reviewed this head costs nothing and adds no latency. Evidence is a
  submitted review *or* an inline review comment whose own commit id equals the head, by a
  configured login **that GitHub types as a `Bot`**: the same current-head test
  `review-trigger.md` specifies, reused rather than restated. A review of an earlier head is not
  evidence about this one. That shared test also admits a login the operator declared in
  `--extra-bot-logins`, but the merge gate does not pass that declaration through, so at *this*
  call site the `Bot`-type requirement still holds: a configured reviewer GitHub reports as a
  `User` never clears the hold early, so every merge waits the full window. Fail-closed, but
  slower.
- **The window bounds it.** A reviewer that never engages must not wedge a PR, so the hold expires
  rather than waiting forever. Past the window the gate stops waiting and merges on its ordinary
  criteria. The window is therefore a latency budget, not a review requirement: it buys the
  reviewer time, it does not guarantee a review happened.
- **An unestablishable head age holds rather than merges.** If neither clock below can be read,
  whether the reviewer still owes this head a review is undecidable, and a transient read failure
  must not be the thing that silently disables the hold. The block is self-clearing on the next run.
- **Both keys or neither.** Either alone is a usage error (exit 2), not an inert flag. A
  half-configured hold must never read as an active one. No duration is defaulted in the gate:
  how long a reviewer takes is a property of that reviewer, so the operator supplies it.

Set the window above the reviewer's observed latency, measured against that reviewer rather than
inherited from this file. Priced honestly, the hold costs up to one window of latency on any merge
whose head the reviewer has not yet reviewed, including every merge when the reviewer is down,
in exchange for not merging past a review already on its way.

**Which clock the age is measured on**, in order, because the difference decides whether the hold
fires at all:

1. **The most recent CI start on the live head**, read from the **raw** status-check rollup the
   gate already fetches: no extra request, and raw rather than classified because the classifier
   keeps only the newest run per check identity. GitHub generates the timestamp after the push, so
   it can only make a head look *more* recent than it is, which errs toward holding.

   **Newest rather than oldest, and the direction is the safety property.** Check runs live on the
   SHA, so a head returning to a previously-checked SHA, force-push A → B → A, still carries A's
   original runs even though the re-push draws a fresh review. Reading the oldest would call a
   brand-new head settled and merge straight through the window. The cost of reading the newest is
   bounded and lands on latency: a re-run extends the wait by up to one window, and a head the
   reviewer has not reviewed is one that should be held anyway.

   **The same timestamp is also the review-recency floor.** GitHub keeps a review against the SHA,
   not against the head position, so the earlier occurrence's review of A still matches `commit_oid`
   when A returns as head, and matching on the SHA alone let that stale review clear the hold
   before any clock was read, restoring the race through the short-circuit rather than through the
   clock. A review clears the hold only when it postdates the newest CI start on the live head; one
   that cannot be dated does not clear it. A check start cannot distinguish a restored head from a
   re-run on the standing head, so a re-run minted after the review re-arms the hold for up to one
   window instead of short-circuiting past it. That is the fail-closed direction, paying latency to
   refuse the safety failure.

2. **The head commit's committer date**, only when the rollup carries no usable timestamp. A weaker
   proxy that errs the wrong way: a commit pushed long after it was written, whether from local
   batching, an offline delay, or replaying an existing commit, reads as already-settled, and the hold silently
   does not fire on exactly the push that triggered a fresh review. A repository with no checks on
   its PRs gets only this fallback, so the hold is best-effort there.

**One residual, stated because it is not closed.** If a force-push back to a previously-checked SHA
produces new check runs, the newest timestamp is fresh: the head is aged from it, and any earlier
review of that SHA falls below the recency floor, so the hold fires correctly whether or not that
review exists. If GitHub instead reuses the existing results and mints none, the rollup carries only
the old timestamps, there is no floor above them, and that head reads as settled. Which of those
happens is not verified here, and no queryable "this SHA became the head at T" record covers both
ordinary pushes and force-pushes. The force-push timeline event covers only the latter. Treat the
hold as strong for ordinary pushes and best-effort across a head reverting to an already-tested SHA
that mints no new checks.
