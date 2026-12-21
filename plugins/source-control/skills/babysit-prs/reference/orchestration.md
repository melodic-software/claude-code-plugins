# Orchestration

## Contents

- [Companion spoke](#companion-spoke)
- [Fan-Out Gate: `needs_worker`](#fan-out-gate-needs_worker)
- [Concurrency Cap](#concurrency-cap)
- [Concurrency Guard](#concurrency-guard)
- [Cross-PR Dependency Signaling](#cross-pr-dependency-signaling)
- [Main Agent Responsibilities](#main-agent-responsibilities)
- [Fix-Round Cap](#fix-round-cap)
- [Flake Cap](#flake-cap)

This file governs acting cycles in every tier: safe (default), worker, and autopilot. The tier
governs which mutations the workers and gates dispatched here may perform (see this skill's
`SKILL.md`). Angle-bracket slots (`<watched-owners>`, `<self-logins>`, `<state-dir>`,
`<worktree-root>`, `<worker-concurrency-cap>`, `<max-quiet-recheck-seconds>`,
`<advisory-fix-round-cap>`) are filled from the effective-configuration block in `SKILL.md`, which
renders every key's resolved value and its unset fallback; `<state-dir>` is the `state/babysit-prs`
subdirectory of the plugin data directory.

## Companion spoke

| File | Covers |
| --- | --- |
| [orchestration-workers.md](orchestration-workers.md) | Merge Conflict Resolution (conflict-worker and orchestrator push contracts), Worker Contract, Worker Prompt Template, Conflict-Worker Prompt Delta, Fallback, Cleanup |

## Fan-Out Gate: `needs_worker`

Spawn a fresh 1:1 worker for a PR **only when the snapshot's `needs_worker` field for that PR is
`true`**. This is a deterministic engine output, not something to re-derive by eyeballing
`material_findings` text or the raw `classification`. The authorship, finding, and approval
classification behind those fields is one shared classifier locked by golden fixtures, the same
classifier the readiness gate and merge gate consume, so eyeballing it is strictly less reliable
than the field it would second-guess, not a safety check on top of it. Read it straight from the
per-PR output of the snapshot engine (see `needs_worker_reasons` for why):

```text
python "<skill-dir>/scripts/pr_queue_snapshot.py" --queue --author @me --owners <watched-owners> --state-dir <state-dir> --write-state
```

`classification` alone is the wrong gate, because `active` is **sticky**: a PR with the same
still-pending CI check, or the same failing check a prior worker already tried and escalated,
reports `active` on every cycle even though nothing changed. Gating on
`classification == "active"` would spawn a fresh worker on that PR forever, a fresh 1:1 agent
even for PRs that are just "still waiting, nothing new". `needs_worker` instead answers a narrower
question: **is there a delta since the last snapshot that a worker could actually act on?**

`needs_worker` is `true` for a PR when any of the arms below hold, each computed against the
previously persisted snapshot for that PR. The arms fall into two groups against
`pr_clean_ready_for_direct_gate` (non-draft, `mergeStateStatus` `CLEAN`/`HAS_HOOKS`, zero
blockers, and no untriaged material bot feedback): **suppressible** arms are fully re-validated by
the direct merge gate itself (`bash "<plugin-root>/scripts/source-control-babysit-merge" owner/repo#42 --allowed-owners
<watched-owners> --state-dir <state-dir>`, read-only; for what `mergeStateStatus` reports, see
[MergeStateStatus](https://docs.github.com/en/graphql/reference/pulls#enum-mergestatestatus)), so one of them firing on a cycle where the PR is already, or just
became, clean/non-draft/zero-blocker/fully triaged would dispatch a worker that finds nothing left
to do. That PR is routed straight to the mode-appropriate direct gate per `SKILL.md` instead.
**Unsuppressible** arms name something the merge gate cannot do, so a worker is still required
even on an otherwise fully clean PR. The engine's late head-ref-uniqueness arm (below the main
gate, once branch writes become allowed) reads this exact `pr_clean_ready_for_direct_gate` verdict
rather than recomputing it, so the untriaged-material clause applies there too.

- **`new_to_state`** (suppressible): the first time this PR has been seen.
- **`head_sha_changed`** (suppressible): the PR's head moved (new commits to evaluate). A routine
  push that leaves the PR clean and zero-blocker at the new head does not itself need a worker;
  the merge gate re-validates the new head's mergeability on its own.
- **`new_blocking_feedback`** (unsuppressible, though it can never actually coincide with
  `pr_clean_ready_for_direct_gate`, since a blocking item always keeps `blockers` non-empty): a
  blocking bot feedback item with an id not seen in the previous snapshot.
- **`new_material_feedback`** (unsuppressible): a nonblocking-but-material bot feedback item
  (execution error, advisory after approval, etc.) with a new id. Never suppressed: this is not a
  blocker, so it can coincide with a clean, zero-blocker PR, and the merge gate never inspects or
  triages bot feedback. Only a worker resolves it. Excludes an id already seen in the previous
  snapshot's blocking set: a blocking bot item triaged via `manage_feedback_ledger.py dispose` (or
  downgraded by an approval-verdict/skip signal) reclassifies from blocking to material at the
  same id and head, which is already-known state, not new material a fresh worker needs to act on.
- **`new_human_blocking_feedback`** (unsuppressible, same non-coincidence caveat as
  `new_blocking_feedback`): a human `CHANGES_REQUESTED`/blocking/unresolved-inline-thread item
  with a new id. An *ordinary*, non-blocking new human comment does **not** set this. It is
  handled per `feedback.md`'s Human Feedback section, surfaced directly by the main agent from the
  snapshot without spending a worker on it. Excludes items authored by the configured
  self-login(s): the worker posts its own prior-round classification replies and `Fixed in <sha>`
  follow-ups under the operator's own login, so counting them would manufacture a self-inflicted
  dispatch that re-fires every cycle. The bot arms get this self-filter structurally (the engine
  never comments as a bot); the human arm needs it explicitly, matching the self-reply exclusion
  `review-discipline.md` §1 already mandates for the worker. A self-authored item still sets the
  human stop and triage blocker. Only the worker-dispatch delta is suppressed.
- **`resolved_human_blocking`** (suppressible): the PR previously required a human stop
  (`CHANGES_REQUESTED` or a blocking/unresolved human item), and now requires none, with no other
  delta. Symmetric to `resolved_blocking_feedback` below: without this arm a PR that just cleared
  its last human blocker would sit unprocessed until `quiet_recheck_due`'s fallback window.
- **`resolved_blocking_feedback`** (suppressible): the PR previously had at least one blocking
  bot feedback item, now has none, and at least one of those ids genuinely disappeared rather than
  merely reclassifying into `material`. A bot blocker clearing at the same head (the bot moves
  `CHANGES_REQUESTED` to `APPROVED`, deletes the comment, or an inline bot thread resolves)
  otherwise leaves every other delta false, so without this arm a PR that just lost its last bot
  blocker would sit unprocessed until `quiet_recheck_due`'s fallback window even though it may now
  be ready for the merge/follow-up gate. The reclassification exclusion mirrors
  `new_material_feedback`'s: a ledger dispose or downgrade moving an id from blocking to material
  is a triage the agent just performed, not a blocker actually clearing, and must not itself
  re-dispatch a worker.
- **`checks_changed`** (suppressible): a genuinely new failing check identity appears, a
  previously failing identity clears, or every check that was pending has now settled. Identity is
  the check type, check name, and workflow name; reports retain the human-readable check names. A
  failed check moving to pending for its rerun has not cleared yet, so it waits until that rerun
  settles. Deliberately narrower than "the failing/pending sets differ at all": a check merely
  *starting* (moving into pending), or one of several pending checks completing while its siblings
  are still pending, is not itself actionable and is excluded so a normal multi-check CI run does
  not dispatch a string of "still waiting" workers as each check finishes in turn. This is what
  correctly re-fires a worker the moment CI as a whole finishes, or the moment a real regression
  appears, without re-firing on every intermediate poll while CI is merely still running. Its
  regression case (a new failing check) can never actually coincide with
  `pr_clean_ready_for_direct_gate` (a failing check keeps `blockers` non-empty); only its "just
  settled clean" case is ever suppressed.
- **`merge_state_became_actionable`** (suppressible): `mergeStateStatus` moved *into*
  `CLEAN`/`HAS_HOOKS` from something else. This is deliberately directional (into, not any diff):
  only the transition into an actionable state is worth a dispatch, and a move out of one, or
  between non-actionable values such as `UNKNOWN`, is not. For the enum's values, see
  [MergeStateStatus](https://docs.github.com/en/graphql/reference/pulls#enum-mergestatestatus). This transition is
  frequently the very thing that makes `pr_clean_ready_for_direct_gate` newly true, in which case
  the merge gate itself is exactly what needs to re-check it.
- **`became_ready_for_review`** (unsuppressible): a draft PR was marked ready for review. Never
  suppressed, even on an otherwise clean, zero-blocker PR: `SKILL.md` requires a worker to assess
  draft completeness on every draft-to-ready transition, and the merge gate only re-validates
  mergeability, never completeness.
- **`worker_checkin_head_unconfirmed`** (suppressible, except see below): the most recent durable
  worker check-in is missing a head SHA or names a different head. This closes the
  snapshot-then-dispatch crash gap: only a check-in for the exact current head suppresses another
  worker when no other delta exists. Suppressed the same as every other suppressible arm above.
  A clean, non-draft, zero-blocker PR never receives a worker check-in in the first place (it is
  never dispatched a worker), so without the suppression this would otherwise be permanently true
  for it.

  This arm alone is not enough to close a second, distinct crash gap: `--write-state` persists
  this cycle's transient state (`is_draft`, feedback ids) unconditionally, but
  `record-worker-checkin` only runs later, write-ahead at actual dispatch. A crash between those
  two writes means the *next* snapshot's `prev` already reflects the resolved delta, so, e.g.,
  `became_ready_for_review`/`new_material_feedback` no longer fire. That leaves
  `worker_checkin_head_unconfirmed` as the only remaining signal, which the direct-gate
  suppression above would then drop too, on a PR this run had already decided required a worker.
  `pending_worker_dispatch_head_sha`, persisted by the same `--write-state` call this cycle
  whenever `needs_worker` is true, records that obligation head-scoped, alongside a
  `pending_worker_dispatch_unsuppressible` flag recording *whether* it was owed for an
  unsuppressible reason. That is the same suppressible/unsuppressible split every other arm above
  already carries, so a crash-recovered obligation is held to the identical bar a same-cycle delta would
  be.

  Confirming that obligation is deliberately **not** the same head-SHA comparison
  `worker_checkin_head_unconfirmed` uses on its own: a head that never changes across cycles
  (e.g. a draft marked ready with no new commit) can carry a check-in from an earlier, unrelated
  dispatch that happens to share that same head SHA purely by coincidence. Read naively, that
  would make the obligation look confirmed before any worker ever saw it. Instead,
  `pending_worker_dispatch_recorded_at` persists *when* the obligation itself was recorded (the
  same `--write-state` call, from that run's own `observed_at`), and the obligation is only
  treated as confirmed once a check-in's own timestamp is at or after that moment. While the
  previous cycle's pending head matches the current head, the obligation was unsuppressible, and
  no check-in at or after `pending_worker_dispatch_recorded_at` exists, this forces a worker
  regardless of `pr_clean_ready_for_direct_gate`, until either a real post-obligation check-in
  lands at that head, or the head moves again (which re-arms `head_sha_changed` with a freshly
  persisted pending head instead). A crash-recovered obligation that was purely suppressible
  (e.g. only `new_to_state` fired, while CI was still pending) is instead suppressed the moment
  the PR becomes `pr_clean_ready_for_direct_gate`, exactly as it would have been without the
  crash. A worker dispatched for it would find nothing left to do, and the direct gate
  re-validates it on its own. A snapshot written before
  `pending_worker_dispatch_unsuppressible` existed has no recorded reason kind and defaults to
  unsuppressible; one written before `pending_worker_dispatch_recorded_at` existed has no recorded
  timestamp, so confirmation can never be proven. Both fail safe toward one extra worker
  dispatch.
- **`foreign_activity`** (L3 foreign-activity detection, a dispatch **suppressor**, not a
  trigger): the engine diffs its own mutation ledger (every comment, push, resolve, and merge it
  recorded performing) against the GitHub timeline events authored by the same `<self-logins>`
  identities. Timeline activity under our own login that the ledger cannot account for means
  another session or machine sharing the login is working this PR right now. When this arm fires,
  dispatch is suppressed for that PR regardless of every other arm, and the cycle surfaces a
  contention report naming the unaccounted events. Back off and report. Never race a foreign
  session for the same PR. The suppression is per-PR and per-cycle: once a later snapshot shows
  every recent same-login event ledger-accounted again, the ordinary arms resume dispatching.
- **`attribution_drift`** (a material-finding **reporter**, not a suppressor): the complement of
  `foreign_activity`. Where that arm reconciles same-login timeline events the ledger cannot
  account for, this one reconciles the writes the ledger did record: for each recorded write with a
  recoverable landed author, it checks that the author is the configured `--intended-write-identity`
  and not merely *some* accepted `<self-logins>` login. A recorded write that landed under a
  different self-login is surfaced as an attribution-drift material finding on that PR's status
  line. The canonical case is a bot write-identity that silently degraded to the operator's
  personal login when a token mint failed. Unlike `foreign_activity` it does not suppress dispatch: the PR
  is still ours to babysit; only the authorship of a past write is wrong, so the finding is
  reported while normal processing continues. Dormant when no intended write-identity is configured.
  Coverage is bounded to the write class the ledger records with authorship (review-trigger
  comments); reactions, classification replies, and branch pushes are not yet reconcilable this way.
- **`quiet_recheck_due`**: the safety-net fallback below, suppressed by the same
  clean/non-draft/zero-blocker condition for the same reason: it would otherwise fire every cycle
  for a PR that, by design, never gets a worker check-in recorded.

### Safety Net: `quiet_recheck_due`

Detection never starves. The snapshot engine re-evaluates every PR on every cycle regardless of
cadence or `needs_worker`, so a quiet PR is never silently un-monitored. What *can* starve is a
fresh worker's independent look, since a PR with zero delta gets `needs_worker=false` indefinitely
by design. To bound that: a non-draft, open PR with no actionable delta this cycle still gets
`needs_worker=true` if no worker has checked in on it within `<max-quiet-recheck-seconds>` (engine
default 14400, four hours), or if no check-in has ever been recorded for it at all, which forces
one catch-up pass the first cycle this gate runs on a pre-existing queue. This exists to catch
what the deterministic delta signals above cannot: a classifier blind spot, or a PR that has
simply been forgotten. Draft PRs are excluded from the fallback (nothing to act on until
undrafted); their `needs_worker` stays governed by the delta signals only. Clean, non-draft,
zero-blocker PRs are excluded too. They are on the direct merge-gate path, not forgotten, and by
design never have a check-in to time out. A configured `<max-quiet-recheck-seconds>` must parse as
a finite number greater than zero; zero, negative, NaN, infinite, and nonnumeric values fail
closed to the engine default instead of disabling the fallback or creating a worker-spam loop.

Record the check-in **write-ahead, at dispatch**, immediately before spawning the worker and not
after it returns. This mirrors how `record-advisory-round` is recorded before the fix round it
gates, not after:

```text
python "<skill-dir>/scripts/manage_feedback_ledger.py" record-worker-checkin --pr owner/repo#42 --expected-head-sha <expected-head-sha> --lease-token <worker-token> --state-dir <state-dir> --apply
```

The durable ledger entry records both the dispatch timestamp and the exact snapshotted head SHA.
This must be unconditional for **every** PR dispatched to a worker this cycle, regardless of what
the worker finds or whether it completes, keeping it independent of worktree cleanup rather than gating it on
"the result was integrated": a `quiet_recheck_due` worker's entire job is to look at a PR where
nothing changed, find nothing to do, and exit. There is no commit, no merge, and often no
worktree mutation to hang an "integration" step off of. An orchestrator that only records the
check-in after a successful fix-and-push will never record one for a no-op or a crashed/stalled
worker, and the fallback clock then never resets. That reintroduces, for exactly the quiet subset
this fallback exists to check on, a fresh worker every cycle (amplified by Active cadence's
5-minute interval whenever any other PR in the queue is active). Recording it at dispatch instead
of at completion has no downside: a PR with a real delta gets re-dispatched by that delta
regardless of the check-in timestamp, so the early write-ahead timestamp only ever matters for the
no-delta case it is meant to bound.

### Explicit Overrides Still Apply

`needs_worker` governs *autonomous* fan-out only. A direct user instruction to widen scope for one
run, such as "include ALL PRs," "1:1 agent per PR even if nothing changed," or "spin up N subagents
if you have to", is a direct order per `SKILL.md`, not autonomous behavior, and overrides the gate for
that run. Do not silently apply the gate against an explicit instruction to bypass it.

## Concurrency Cap

Cap concurrent workers per cycle at `<worker-concurrency-cap>` (default 10), not scaled to queue
size.

Why a flat cap fits better than a formula: once the `needs_worker` gate is in place, the
steady-state number of workers per cycle is small by construction: only PRs with an actual delta,
typically a handful even on a 20+ PR queue. The cap is therefore not a steady-state throttle (the
gate already does that scaling); it exists only to bound the *bursts* the gate does not shrink:
the first-ever run against an existing queue (every PR is `new_to_state`), a base-branch merge or
CI-provider event that flips many PRs' `checks_changed`/`merge_state_became_actionable` at once,
or an explicit user instruction to widen scope. A formula scaled to queue size (e.g.
`min(25, ceil(queue_size / 2))`) would re-couple the cap to queue size that the gate exists to
decouple, for a burst case the formula does not actually help with. A base-branch-merge burst can
hit every open PR at once regardless of queue size.

The default of 10 is sized against two real constraints, not habit:

- **GitHub's documented concurrency ceiling.** Each worker
  issues several bursty `gh` calls (PR view, checks, comments, push) under the same authenticated
  identity. A cap in the 8-12 range leaves comfortable headroom under that ceiling without having
  to reason precisely about per-worker call counts; a cap near or above 25 starts eating into that
  headroom during a genuine burst.
  - **Pointer**: when re-sizing the cap, fetch [About secondary rate limits](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api#about-secondary-rate-limits) live.
- **Human reviewability.** One human reads the results. Roughly ten concurrent lines of activity
  is something a person can sanity-check as results land; well past that, real findings still
  arrive but can no longer be tracked live. That is tolerable as a deliberate one-off under an explicit
  user order, not a sustainable default for a looped run.

When more than `<worker-concurrency-cap>` PRs have `needs_worker=true` in one cycle, dispatch the
first batch up to the cap, wait for that batch to integrate (verify, prune, release each lease),
then dispatch the next batch, keeping concurrent workers at or below the cap. Launch each batch's
worker dispatches together in one message so they run genuinely in parallel; dispatching one at a
time defeats the point of the cap being a *concurrency* limit rather than a total-per-cycle limit.

## Concurrency Guard

Acquire a deterministic lease before cleanup, state writes, GitHub or worktree mutations, or
worker assignment:

```text
python "<skill-dir>/scripts/manage_babysit_lease.py" acquire --scope queue --state-dir <state-dir>
python "<skill-dir>/scripts/manage_babysit_lease.py" acquire --scope worker --pr owner/repo#42 --state-dir <state-dir>
```

- For a queue run, acquire `--scope queue`. For a single-PR run, acquire `--scope worker --pr
  owner/repo#42`. A session sharded to a subset of repositories scopes its queue lease with
  `--repo`, so parallel sharded sessions on different repositories do not contend for one global
  queue scope; worker leases are already PR-scoped and need no extra sharding.
- Retain the opaque token returned by the helper. Exit code 3 means the scope is already held:
  retry the acquire once with `--steal-stale`, which reclaims the lease only when the current
  holder has not heartbeat within its staleness window (`--stale-after-seconds`, CLI default 900),
  the signature of a run killed without releasing, and refuses a still-fresh holder. If the retry still returns
  exit 3 the holder is live; skip without doing cleanup or other work.
- Heartbeat the matching scope and token on a bounded cadence: at least every five minutes (the
  lease's recorded `heartbeat_interval_seconds`), and in particular after the snapshot, while
  waiting on background workers, after each result, and before final cleanup. This bound is what
  protects the lease. A live run that keeps heartbeating can never be stale-taken-over, so never let
  the main run block longer than that interval: run workers in the background and poll between
  heartbeats rather than waiting synchronously. Include the same `--pr` on worker-scope heartbeat
  and release commands.
- A stale-takeover rotates the lease token, so a heartbeat or release that returns exit 3 (`token
  does not match`) means a reclaiming run has already taken the scope from this one: stop every
  mutation for that scope immediately and do not resume. The new owner is now authoritative.
- Release the lease in finally-style cleanup after the result is integrated. Never release a token
  this run did not acquire.
- Before any PR-specific refresh, review trigger, local fix, cleanup, or worker assignment from
  queue mode, acquire a worker-scope lease for that PR. Pass its token to mutation/cleanup
  helpers, heartbeat it through the work, and release it only after its result and cleanup are
  integrated. A single-PR run reuses its already-held worker lease; do not reacquire that scope.
- **Check the worker lease immediately before every worker dispatch, with no exception for a
  follow-up.** Before dispatching any worker for a PR, whether it is the first dispatch this
  cycle or a follow-up/continuation extending scope on a PR already being worked this cycle,
  (re)attempt the worker-scope acquire. When this run already holds that PR's worker lease from
  earlier in the cycle, pass its retained `--token` on this recheck: `acquire` recognizes a
  matching token as re-affirming its own live lease and succeeds, extending the TTL, whereas a
  bare acquire with no token treats even this run's own live lease as a foreign collision and
  returns HELD, which would wrongly block dispatching the very worker this run legitimately
  reserved the lease for. Omit `--token` only when this run does not already hold that PR's lease
  this cycle, so a genuine foreign holder is still detected correctly. If it returns HELD (exit
  code 3) with an unexpired `expires_at`, do not dispatch a new worker for that PR: a worker may
  still be running against it. Wait for that worker's completion notification instead; only when
  there is strong reason to believe the held lease is a stale, abandoned artifact, verify against
  `expires_at` (and use `--steal-stale` per the retry rule above) before treating the PR as free.
  Query lease state directly rather than relying on "I dispatched a worker for this PR earlier, it's probably done by now" as
  justification to skip this check. The check is cheap and authoritative; memory of an earlier
  dispatch is not.
- **Continue or check on a possibly-still-running worker through the harness's agent-messaging
  capability** (in Claude Code, the `SendMessage` tool targeting the worker's agent id), never by
  a new dispatch: a second worker in the same worktree is exactly the concurrent-write collision
  the lease check above exists to prevent. For how Claude Code continues an existing subagent, see
  [Resume subagents](https://code.claude.com/docs/en/sub-agents#resume-subagents). If the
  harness has no way to message an existing agent, wait for that worker's
  completion notification rather than dispatching again.

## Cross-PR Dependency Signaling

A worker is scoped 1:1 to its own PR and never reaches across PRs. When it discovers, mid-fix,
that its PR is coupled to another open PR, that discovery travels back to the main agent, which
owns cross-PR ordering because only it holds the queue-wide view and the leases. Coupling means
one must merge first, two share a migration, or a change lands correctly only alongside the other
(for example `owner/repo#123 ↔ #456`). This worker→main direction is the
reverse of the main→worker messaging in the Concurrency Guard above and uses the same mechanism
(in Claude Code, the `SendMessage` tool, here targeting the main agent's id). Signal live when the
coupling blocks the current PR's progress; otherwise carry it in the worker's normal return
(Worker Contract in [orchestration-workers.md](orchestration-workers.md#worker-contract)). Either way the coupling is a material finding. A worker that acts on the
other PR itself, rather than signaling, breaks the 1:1 scope and the Concurrency Guard's
same-worktree protections.

## Main Agent Responsibilities

- After acquiring the queue lease, prune unleased clean merged/closed PR worktrees
  (`worktrees.md`) and reap expired worker leases (the lease helper's `reap --apply`) before
  discovery. A worker lease whose holder never released it (crash, or the PR was merged/closed and
  nobody re-acquired that scope again) is otherwise left behind forever with a stale `expires_at`;
  `acquire` already treats it as free to take over, but nothing else removes the dead file, so the
  lease directory accumulates garbage indefinitely without this step. Like the worktree prune,
  `reap` defaults to a dry run; only `--apply` deletes. Snapshot mode and single-PR mode do not
  run global cleanup.
- Run the snapshot engine before classification, PR mutations, or worker assignment. Cheaper
  targeted-only cycles, a worktree prune plus direct-gate rechecks against already-known PRs
  with no queue-scope snapshot call, are a per-cycle optimization *on top of* periodic full
  discovery, never a substitute for it: they can only ever re-examine PRs already known, so newly
  opened PRs stay invisible for as long as this pattern continues, and the trap is that it keeps
  looking sufficient precisely because it keeps finding real work. Enforce the bounded full-sweep
  interval in `cadence.md` regardless of how many consecutive cycles have gone targeted-only.
- Process guarded branch refreshes (`freshness.md`) before worker assignment. This is orchestrator-only.
  A refresh is terminal for that PR's current cycle; wait for a later snapshot before doing
  anything else on it.
- Process eligible one-shot review-trigger requests (`review-trigger.md`, when configured) before
  worker assignment. This is orchestrator-only. After posting, the trigger is terminal for that PR's
  cycle; defer the PR until a later snapshot.
- Decide which PRs are actionable from the snapshot, safety rules (`safety.md`), and bot-feedback
  policy (`feedback.md`).
- After triaging a blocking bot feedback item as an approval, stale, or non-actionable, record a
  durable disposition with `manage_feedback_ledger.py dispose` while holding that PR's worker
  lease, so later snapshots report it as material history instead of a blocker.
- Before starting an autonomous fix round for advisory-only bot findings (`P2`/nonblocking
  suggestions), run `safety.md`'s (a)/(b)/(c) taxonomy over this round's findings, record the
  round write-ahead with `manage_feedback_ledger.py record-advisory-round` carrying one
  `--finding-class` per finding, and stamp each D5 reply row with its class marker, all **before**
  dispatching the fix. The taxonomy is a per-round duty, not an escalation-time one: the
  second-consecutive-all-(c) tripwire is decided from the classes earlier rounds recorded, so a
  round that classifies only when an escalation is already being prepared leaves the tripwire
  nothing to read; the helper refuses an unclassified round for that reason. The snapshot's
  `advisory_fix_rounds.non_convergence_tripwire` reports where the PR already stood and the
  helper's own return is what arms this round. Neither is reconstructed from GitHub, per that
  same section. Keep iterating while rounds make real progress against real findings; only when
  the helper reports the cap reached, the rare runaway-loop case, report the findings for user
  decision instead of fixing. Clear blocking defects are never capped.
- Spawn at most one worker per PR whose snapshot `needs_worker` is `true` this cycle (see the
  Fan-Out Gate above), batched up to `<worker-concurrency-cap>`, when subagent tools are
  available. Immediately before spawning each such worker, record its check-in write-ahead with
  `manage_feedback_ledger.py record-worker-checkin` under that PR's worker lease,
  unconditionally, regardless of what the worker later finds or whether it completes; see the
  Safety Net section for why this must happen at dispatch, not at cleanup.
- **In a thread-resolving tier only** (`worker`, `autopilot`), route every addressed-but-unresolvable
  current bot thread a worker reports to the independent resolution dispatch
  ([`independent-resolution.md`](independent-resolution.md)), while that PR's
  worker lease is still held and before [Cleanup](orchestration-workers.md#cleanup) releases it. **The safe tier dispatches nothing.**
  It never resolves threads (`SKILL.md`), and a dispatch it made would resolve one through a
  subagent, so it reports the thread as a blocker and stops there. The orchestrator does not resolve the
  thread itself: it holds the merge decision, so adjudicating the thread that unblocks its own merge
  is the same self-certification the worker-side `isOutdated` guard exists to prevent, moved one hop
  up. It dispatches a fresh subagent that authored neither the fix nor the counter-evidence, which
  re-derives the evidence at the live head and resolves through the guarded wrapper's
  `--independent-resolver` mode. Every bound that dispatch cannot cross falls back identically,
  whether a security/P1 thread, a multi-finding thread, a human thread, evidence the world rejects,
  or no subagent tools to dispatch to: leave the thread unresolved, do not merge, and report the PR with the
  addressed-but-unresolvable thread named. Never resolve past a refusal, and never reach around the
  wrapper.
- A merge the gate reported `"action": "enqueue"` (`enqueued: true`) is queued, not merged,
  whether the async API or the CLI merge ([GitHub](../../../reference/providers/github/babysit-prs/safety.md#a-cli-merge-the-queue-took)) put it there. Keep the PR and its worktree, and let a
  later cycle's gate run read its queue entry: still queued (`mergeQueue.position`) is "queued,
  may still land"; merged ends it like any merge; `dequeued: true` is reported as dequeued, and the
  next cycle gates it again. A merge reported
  `status: pending`, or any run reporting `"action": "merge-pending"` (`mergeQueue.unconfirmed:
  true` included: a CLI merge the queue has not shown yet), is still live on GitHub
  and may land whatever the gate now says: report it as "merge may still land", keep the PR, and
  let the next cycle read it again. `mergeUnconfirmed: true` or `stackVerification.verified` other
  than `true` goes to a human ([safety-merge-lanes.md](safety-merge-lanes.md#async-merge-path)).
- A PR whose snapshot reports `checks.approval_held` waits on a maintainer, not on CI or a fix:
  report it for human approval and dispatch no worker for it (`stuck-checks.md`).
- Keep state, cadence updates, and triage reporting in the main agent.
- Delegate PR work to active workers without duplicating it locally while they run.
- Integrate worker results by verifying pushed commits, updating state, pruning clean worktrees,
  and reporting only material outcomes.
- A worker's own report of "still waiting" is not progress. If a worker returns the same no-change
  status twice in a row for one PR, stop it (the runtime's task-stop capability, not a third
  patient wait) and run the read-only merge-gate/state check yourself instead of resuming it a
  third time. A worker that is genuinely mid-fix reports what it changed on the very next turn,
  not another "still waiting"; two consecutive stalls is the signal something (a self-armed poll
  loop, a runtime tool wait) is substituting for work, not indicating slow CI.

## Fix-Round Cap

This cap is scoped to **advisory** findings only (`P2`/nonblocking suggestions) and is the same
cap the Advisory Fix-Round Cap in `feedback.md` defines and `manage_feedback_ledger.py
record-advisory-round` enforces, durable in the mutation ledger. Rounds recorded in an earlier
cycle count against this same PR's total, and the ledger refuses a round beyond the ceiling
regardless of which cycle asks. `<advisory-fix-round-cap>` sets that ceiling deliberately high: it
is a safety backstop against a genuinely stuck or looping worker, not a normal operational limit
meant to stop iteration on real, still-fixable findings. The default expectation is to keep
iterating and driving the PR toward mergeable through as many advisory rounds as it takes,
resolving each advisory thread genuinely addressed and reporting progress after every round, for
as long as real progress is being made or real findings remain. A PR whose advisory findings keep
growing after each fix with no convergence is the resilience case the cap exists to catch: once
the ledger reports the cap reached, report it as fixed-and-pending with the specific remaining
item and let the user decide from there. Before framing that report, or any
non-convergence/cap-policy question, as needing a user decision, verify per `safety.md`'s Verify
Before Escalating Non-Convergence section: read the actual unresolved-thread content first, not
just the round count.

This cap never applies to failing CI or `P0`/`P1`/regression-severity findings. Per
`feedback.md`, those blocking defects are never capped; keep fixing a genuine blocking defect for
as many rounds as it takes within the cycle. When a PR has both blocking and advisory findings
outstanding, only the advisory-finding rounds count against this ceiling; continue blocking-defect
rounds uncapped.

## Flake Cap

A failing check gets one rerun per PR head. If it fails again on that same head, the failure is
real: fix it as a branch-owned failure or report it, and do not rerun it a second time. A push
that changes the head gives every check one new rerun, because the cap is counted per PR, head
SHA, and check (type, name, and workflow).

Whoever triggers the rerun, orchestrator or worker, records it first, write-ahead, under that
PR's worker lease:

```bash
python "<skill-dir>/scripts/manage_feedback_ledger.py" record-rerun --pr owner/repo#42 --expected-head-sha <head-sha> --check-id <rerun-id> --lease-token <worker-token> --state-dir <state-dir> --apply
```

`<rerun-id>` is the 32-character lowercase hex `rerun_id` the snapshot lists for that check. In
the text output each failing check has its own line, `failing check: rerun_id=<id> name="<name>"`,
and the id is the hex right after `rerun_id=` at the start of that line; the name after it is
JSON-escaped and is never a source for the id. In `--json` output it is the entry's `rerun_id`
under `checks.failing_identities`. Copy only the hex id,
never the name beside it. Never put a check or workflow name in this command or any other shell
text: a fork PR names its own jobs, so the name is attacker-controlled, and double quotes still run
`$(...)` and backticks inside it. The helper exits 2 if two different failing checks share the id;
report that PR and record nothing. The helper resolves the id against the stored snapshot
and accepts only a check that snapshot lists as failing at that head; it exits 2 on a malformed
or unknown id. It exits 4 when the check already had its rerun at this head; treat exit 4 as the
cap firing, not as a tool failure to retry. Without `--apply` it reports the same verdict and
records nothing. The record lives in the durable mutation ledger, so a rerun from an earlier cycle
or an earlier session counts.

This cap counts reruns only. Fixing a failing check is uncapped, as the Fix-Round Cap above
states.
