# Safety Rules: Unattended Merge, Harness Permissions, and Never-Do Policy

## Contents

- [Unattended Merge Path](#unattended-merge-path)
- [Harness Permission Layer](#harness-permission-layer)
- [Never Do Automatically](#never-do-automatically)
- [Human Comments](#human-comments)
- [Comment Policy](#comment-policy)

Companion to [safety.md](safety.md), [safety-wrappers.md](safety-wrappers.md), and [safety-merge-lanes.md](safety-merge-lanes.md).

## Unattended Merge Path

`--unattended` on the merge gate runs it under the unattended merge policy. It stays off unless
the repository's `docs/conventions/pr-pipeline.yaml`, read at the pull request's base SHA and at
the default branch head, sets `merge.authority: local-babysit` and a `merge.agent-identity`. Each
setting takes the stricter of the two values, except `merge.risk-escalation-minutes`, which keeps
the base's, and `merge.max-in-flight`, read at the head alone so a raised cap applies at once. A
different authority, or an identity set on one side only, is the stop `authority-differs`; two
different identities refuse. During an authority switch, the old lane's runs on pull requests whose
base predates the switch stop with `authority-differs` and dequeue the identity's entries, the new
lane's included, until those bases move past the switch. The gate decides in this order, and
any refusal is the blocker `unattended merge refused: <reason>`:

1. Identity: the token acts as `merge.agent-identity`. Then the credential chokepoint:
   `gh auth status` lists no other account on any host. A session holding only the identity
   cannot act as a human anywhere, thread resolution included.
2. The kill switch, then a base that is the default branch, the only branch the post-merge check
   judges (`base-not-default:<ref>`; an unreadable default branch is `default-branch-unreadable`),
   then the post-merge check (`babysit_postmerge`) from the floor (the enabling
   config commit, or the newest clear of a demotion record when later: a human close, or main's
   green run past a red-main record). A refusal here or
   above leaves `unattended.enabled: false` and stops every later read.
3. The rung (demotion record and `CLAUDE_LANES_MERGE_RUNG_CAP`), the merges in flight (the
   identity's queue entries plus its unverified merges, refused at `merge.max-in-flight`), the
   promotion evidence (`unattended.promoted`, from the babysit-loop resolver, which reads its four
   options from the operator's managed and user settings, never from arguments or the
   environment), and eligibility. The cells are the effective rung's, never the pull request's
   work class: rung `merge` (`C2`) needs `C2-auto-merge`, rung `merge-reviewed` (`C3`) every C3
   cell (`promotion-unqualified:<rung>` otherwise, naming the rung by its code); an unreadable or untrusted resolver refuses as
   `promotion-unqualified:<reason>`. A settings file, or a binding, probe root, evidence source or
   checker it names, that the lane user can write, or replace through any directory above it,
   refuses; every worktree of the checkout is passed to the resolver as a `--worktree-root`, so a
   surface in a sibling worktree refuses too. After a demotion record the resolver's
   `--window-start` adds a `gate-failure` per promotable cell at the record's creation, so each
   cell stays unpromoted until the evidence source holds a `re-earned` event for it counted from
   that creation or later, and a re-earned cell is read only from an events file whose sidecar
   `generated_at` is within `promotion_evidence_max_age_hours`: stale evidence, or a bound that is
   unset or whose settings file the lane can write, refuses.
   Past an on rung, an in-flight refusal of a pull request that has no merge-queue entry of its
   own and is not a Dependabot pull request stops the reads there: the promotion evidence,
   eligibility, and step 4 are not read, `unattended.promoted` is `null` (`true` in the pr-merge
   lane, which reads no promotion), and the refusal is `in-flight:<reason>` as it would be
   after the full read. A queued pull request, a Dependabot one, or one whose queue read was not whole
   is still read in full.
   In the pr-merge lane, eligibility admits a pull request the lanes App opened or one it adopts:
   an unheld, ready pull request of a trusted-actor-list account, matched by account id, a
   person's once idle (`adoption_refusal`; owner decisions Q22 and 2026-10-22; the pr-pipeline
   README's "The pr-merge lane"), idleness read from trusted-actor activity
   (`trusted_activity`) and the head's arrival (`_head_last_seen`), never the raw `updated_at`
   any commenter moves; an OWNER, MEMBER or COLLABORATOR account's changes-requested review or a
   person's hold-phrase comment still counts. The decision records why
   as `eligibility.adoption`; its path
   floor scores only changed paths a commit not the author's own (verified, author and, for a
   person, committer) touched (`foreign_paths`). The lane's
   own queue entry at the current head (`lane_queued_at_head`) keeps adoption though trusted
   activity is fresh, until anyone else comments or reviews after its pin.
4. For an eligible pull request: the review-lane evidence bound to the head, and the diff score.
   That score, the diff risk score, rates the diff and the review-lane evidence by fixed rules as
   LOW, MED or HIGH, with its reasons. It is not the merge-risk rating, which a model gives.
   A head commit whose author or committer is linked to no account refuses
   (`head-pusher-unproven:<sha>`): its pusher cannot be shown not to be a human. So does a pull
   request whose commit count exceeds the commits the list returned.
   - **Pointer**: when the commits list's cap matters, fetch
     [list commits on a pull request](https://docs.github.com/en/rest/pulls/pulls#list-commits-on-a-pull-request)
     live.
   No work class is read: the only class-named check is the trust hold, which refuses an issue
   carrying `provenance: untrusted`, or one a non-human removed it from. Eligibility
   also needs the linked issue vouched for by a human (`issue-not-vouched:<why>` otherwise): a
   write-access human wrote it and no non-human, or anyone through an App, retitled it
   (`title-edited-by-non-human`) or edited its body since (`body-edited-by-non-human`; an edit history read short or with a deleted edit refuses too),
   or one applied the tracker's admission label (`agent-ready` unless the tracker binding
   maps the `autonomous-eligible` role, read at the base branch through
   `scripts/babysit_tracker_binding.py`) in person with no body edit or
   title change after (`title-edited-after-label`). Either suffices. Who applied that label,
   and who retitled or edited a write-access human's issue, count only with
   `merge.vouch-provenance-hold: true` (default off, which logs each act it skips): then a
   human's issue a non-human edited or renamed is vouched for again once a person re-applies the
   label after the edit, and an issue the lanes App both filed and admitted refuses as
   `issue-not-vouched:labeler-not-human` until a person re-adds the label. The same switch
   decides whether a bot or App applying the opt-in label refuses as
   `opt-in-label:labeler-not-human` or `opt-in-label:labeler-via-app`. A LOW score merges, and so does a MED one whose
   every reason is a size or reported review-finding reason (`diff_risk.holds`): an open claude-review finding and an IMPORTANT
   or SUGGESTION security finding are reported and do not hold; an unbound or missing review
   lane, an unread file listing and every HIGH reason hold. The security lane holds only on a
   CRITICAL finding, and a change adding or widening a trusted-actors entry scores HIGH as
   `trust-gate:trusted-actors`. The HIGH path floor holds only the takeover set
   `diff_risk.py`'s docstring names, and only while `merge.diff-check.path-holds` is true; the
   manifest review below holds only while `merge.diff-check.high-path-floor` is true, and both
   are off when absent, with each skipped hold listed in `risk.pathHoldsSkipped`. A plugin or marketplace manifest change scores HIGH as
   `manifest-review-required` only when it installs or runs something new: an executable
   `plugin.json` key, or a marketplace plugin added, removed, renamed or re-sourced. A change that could start
   a real new charge scores HIGH as `cost-review-required` in both lanes, floor or not, until the body
   links an owner `**Decision recorded.** Cost:` comment on the closing issue or the pull request
   that quotes the owner after `verbatim:` (and links its owner-decisions row when `owner_decisions_record` is configured)
   (`cost_decision`); subscription or prepaid spend is the reported, non-holding MED `cost-finding`,
   and a new secrets reference or model leg holds as `secret-exposure-review` or
   `agent-surface-review`, a workflow token that gains a write scope as
   `permission-widening-review`, and an added `pull_request_target` or `workflow_run` trigger as
   `privileged-trigger-review`, all of which a person clears. A pull request that changes a lane
   source binds its review lanes only on `pr-review-main.yml`'s verdict from main
   (`babysit_review_evidence._main_bound`); a designed stop that review recorded on the head
   (`verdict=none reason=<reason>`) binds nothing and names the unbound reason
   `main-review-stop:<reason>`; while that review may still come for the head
   (`babysit_review_evidence.main_review_pending`) the reason is `main-review-pending` and the
   security lane carries no CRITICAL count, so the hold waits rather than escalating.
   Which changes count as which is in that docstring.

Check-only (no `--merge`) writes nothing and reports the whole decision under `unattended`. With
`--merge`, under the identity only: a kill-switch, unreadable-default-branch, post-merge or rung
refusal dequeues every entry the identity enqueued; a queued identity entry that gained a hold
(`do-not-merge` or the human-gated label, `needs-human` by default, a blocking
comment from an owner, member or collaborator, the opt-in label removed, or put back after the
enqueue by anyone but a human in person) leaves the queue, as
does the assessed pull request's own entry when this run finds it ineligible, unpromoted for its
rung (`promotion-unqualified:<rung>`, an unreadable resolver included), on a base that is not the default branch, or scored MED or HIGH
(`risk:<score>`); one failed dequeue does not stop the others. An eligible MED or HIGH pull
request gets one `<!-- babysit-merge-risk -->` comment, rewritten only when the score, reasons or
head change. When the identity's comment read before this run already says the same (score,
reasons and head) and has for at least `merge.risk-escalation-minutes` (default 60, timed from its
last change; 0 is no minimum), the refusal persisted: the comment is rewritten once to end with
`RISK_ESCALATION_LINE`, then the tracker's human-gated role label is added through the escalation
contract unless a label matches it ignoring case. The minimum lets a review
still running at the head, which scores MED, finish first. Changed reasons rewrite the comment and
restart the time; a new head or a LOW score adds no label, and no run removes it. A LOW score
rewrites the identity's refusal comment naming that head, unless it carries
`RISK_ESCALATION_LINE`, to `risk_cleared_body` once, so a later refusal at the head starts its
time afresh; it uses the comments the evidence read already holds and writes nothing when they
were not read. A pull request
whose reads stopped at the in-flight refusal (step 3) gets neither that comment nor the verifier escalation in that run: it is not queued, so no entry of its own
waits on them, and the first run that reads it in full below the cap writes both. In the
pr-merge lane the verifier verdict is read before the review evidence and the score: a verifier
refusal stands whatever the diff scores, so that run reads neither, reports the `verify:` reason,
and leaves the risk comment to the first run the verifier passes. A
ready LOW pull request on a merge-queue base is enqueued at the pinned head, only
when that full SHA is the head the policy scored, after a
second kill-switch read and a second read of the opt-in label (presence and provenance), after an
armed auto-merge is disarmed and refused instead, only while the merge queue has removed that head
for failed checks fewer than `merge.max-queue-ejections` times (default 2) since it last changed
(at the cap, a removal whose merge-group run failed on an infra cause
`merge.queue-ejection-infra-causes` names alone is not counted once its reset, or an hour, has passed; a refused head gets one `<!-- babysit-merge-queue-ejections -->` comment linking the failing
`merge_group` runs), and after a
`<!-- babysit-merge-pin sha=<S> rung=<C2|C3> -->` comment records the pin for the post-merge
read-back and the effective rung for the promotion-evidence publisher (the read-back also accepts
the older shape with no `rung=`). When the
identity's earlier queue entries and its unverified merges already reach `merge.max-in-flight`
(default 1), the new entry dequeues itself. The enqueue returns before
the queue lands the pull request, so a later run with
`--state-dir` that reads the entry back merged at its pin dispatches the full `pr-require-checks`
run with `merged: true`. It exits `10` while a refusal stands, such as the merge it just read
back filling the in-flight cap (always so at the default of 1), and `0` when the cap still has
room; a failed dispatch is reported as `dispatchError`, and the next cycle's
`babysit-postmerge.sh --remediate` dispatches it.

Named residuals:

- `performed_via_github_app` is checked on label events only. A GraphQL thread resolution, a
  comment and a demotion record's close carry no such field, so an agent acting through an App on a
  human's token passes there. Lanes hold only the identity token (D9), which closes it for lanes.
- A human close of any demotion record restarts the floor in full: earlier auto-merges that were
  never verified are no longer judged. A red-main record cleared by main's green run restarts it
  at that run's creation: the earliest qualifying run of every green schedule and dispatch run
  created since the record, so newer runs never move it.
- A demotion record transferred out of the repository or deleted stops holding the rung. Only a
  person with write permission can do either; a failure the post-merge check still finds refuses on
  its own and files a new record.
- After a dispatch deadline with no unedited pin comment, an identity merge fails the read-back and
  a demotion record is filed. A native auto-merge the identity armed on its own same-repository
  pull request no later than its enqueue, and did not disarm since, needs no read-back: it
  verifies on the dispatch and canary runs alone.
- Arming a pull request that is already mergeable enqueues it at once, and GitHub records only
  the identity's `AddedToMergeQueueEvent`, no auto-merge event. An identity arm that posts the
  gate's pin for the head first, and arms nothing when the pin fails to post, therefore reads back
  against its pin, and a push after the arm fails the read-back. A
  merge of that shape with no pin is still native when every enqueue on the pull request is the
  identity's, the read holds the whole enqueue history, and `merge.lane-prs` is `native` at the
  merge commit's first parent; a config that cannot be read there keeps the read-back. Even then,
  an unedited identity pin that stands is read back: a match verifies and a mismatch fails. Only
  a merge of that shape with no unedited pin skips the read-back: one armed with no pin posted
  first, or one whose pin was edited or deleted after the enqueue.
- A native merge's head is compared with no vetted head: a writer's push after the arm (a
  writer outside the disarming push paths above) leaves auto-merge armed, and that head merges natively with no
  read-back. `ci-status` still runs the hold rules on the merge-group head.
- Event times have one-second resolution, so an identity arm in the same second as a gate enqueue
  counts as at or before it, and that gate merge reads as native and skips its read-back. So does
  an arm between the gate's disarm check and its enqueue.
- The pull request's author can apply the opt-in and admission labels, and remove the
  untrusted-provenance label:
  provenance asks only that a human with write permission did so in person, within write-access
  trust.
  Label provenance also cannot tell the operator from an agent driving the operator's own `gh`
  token.
- The post-enqueue room check reuses the unverified count the gate read. An identity entry that
  lands between that read and the queue re-read counts as neither queued nor unverified, so
  concurrent hosts can exceed `merge.max-in-flight` by the entries that landed in that window. The
  `pr-merge` workflow's concurrency group serializes CI runs, so only several local hosts race.
- `merge.max-in-flight` is read at the default branch head once per cache window
  (`run_cache.MAX_AGE`), shared by the run's gate processes in that window, so a changed cap
  applies to every candidate, whatever its base, once the window ends. The room check after an
  enqueue reads it again, uncached. When the gate cannot read the head's config at all, it
  refuses, since that config also tightens every other setting. When only the cap's own read
  fails, the lower of the base commit's cap and the head's applies; in the room check, the lower
  of that and the cap the gate applied.

Operator runbook: the refusal `in-flight:merged-history-truncated` (or an unreadable post-merge
verdict naming the read limit) means more merges landed since the floor than the history read
covers (30 pages of 100). Restart the floor: close a demotion record directly as a human, or merge
a commit that re-enables the path in `docs/conventions/pr-pipeline.yaml` (the floor is the start
of the current enabled run, so turn the path off and on again).

It refuses `--allow-dependency`, `--auto`, `--allow-unpinned-head`, `--stacked-prs`,
`--allow-unprotected` and a merge without `--expected-head`. No tier passes the flag. Separately, plain `--merge` refuses at exit 10
when the token's login is the repository's configured `merge.agent-identity`: that identity may
merge only through `--unattended`.

## Harness Permission Layer

A permission denial can come from two different layers. Tell them apart before deciding how to
react. Never retry or route around either one.

- **Harness/runtime permission denial.** The host runtime's own permission layer (its rules plus,
  in some runtimes, an auto-mode safety classifier) blocks a tool call before any skill script
  even runs; this is a policy decision made by the harness, not by this skill. Treat it as the
  "permissions are missing" [Stop And Ask](safety.md#stop-and-ask) case: do not retry the call, do not route around
  it with a different tool or approach, and report exactly what was attempted and that the
  harness blocked it.
- **Script-level gate denial.** A skill script or wrapper runs to completion and itself returns a
  deliberate non-ready or refused result: the merge wrapper reporting `ready: false` with a list
  of blockers, or the lease helper exiting `3` because the requested lease is already held by
  another run. This is expected, structured output from the script's own gate, not a permissions
  problem. React to the reported blockers or exit code per the relevant reference file; never
  bypass the gate and never retry as if it were a transient failure.

The harness layer is independent of, and sits above, the wrapper gates: it can deny a mutation
the wrapper gate has already proven ready and in-tier. That denial is an environment-level
ceiling this skill's own contract has no authority over. It is a normal, expected outcome to plan
for, not a bug in this skill, a stalled worker, or a reason to retry with broader permissions.

Configuring that host layer means deciding which of this lane's entry points mutate, which flags
gate which guard, and where each refusal is enforced. Those facts are in
[reference/guard-contract.md](guard-contract.md), generated from the table
`scripts/tests/test_guards.py` executes against the real entry points, so a rule written against
a row cannot silently outlive the guard it cites. Cite a row ID; do not restate the behavior in
the consuming configuration.

**Classifier denials follow the same rule.** A retried classifier denial can succeed, but
follow the never-retry bullet above for classifier denials too: report the denial, never retry it.

### Lane-Script Reachability (operator prerequisite)

That ceiling reaches the lane's own scripts, not just GitHub-mutating commands. Every tier proves
readiness with a bundled script: the Python engine and gates under `skills/babysit-prs/scripts/`,
the guarded wrappers and the plugin-scope helpers under `scripts/` that the
Python-free degrade path itself depends on, including the **read-only** merge-readiness check,
which mutates nothing and is still a shell invocation the host may deny. So those scripts being
invocable without a per-call denial is a declared prerequisite of the lane, on the same footing as
Python.

**The no-degrade half is narrower than the prerequisite, and that distinction is the point.** It
binds the paths that *prove readiness*: the readiness gate and the read-only merge-readiness
check. Unlike Python those have no degrade tier, because there is no permission-free path to a
proven readiness verdict, and a verdict that was never produced cannot be handed to anyone. A
denied *mutation* is not in that set: there the gate has already proven the PR ready, so
Pinned-Command Degradation below degrades it to a ready-to-execute operator handoff. So the
prerequisite covers reachability of every bundled script; the no-degrade rule covers the check
paths only.

**What this prerequisite rests on.** With `autoMode.classifyAllShell` enabled, every narrow Bash
allow rule is suspended, including grants purpose-built for this lane's scripts, so under that
configuration even the compliant `bash "<plugin-root>/scripts/…"` form reaches the classifier
like any other command. Reachability is therefore a property of the operator's configuration, never
of the path form alone. A denial of a raw interpreter invocation (`python …/babysit_merge.py …`)
says nothing about the sanctioned form; that spelling is forbidden by this file regardless.

The grant is the operator's, never the plugin's. A plugin cannot ship permission rules, and an
agent must not broaden its own. The allow-rule shape guidance, and the official sources behind it,
are owned by the marketplace's permission-rule-hygiene convention:
<https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/contracts/permission-rule-hygiene/README.md>.

Reachability is **not** implied by a `permissions.allow` rule. Whether shell allow rules resolve at
all while a host safety classifier is active is governed by the host's own auto-mode configuration.
Read [auto-mode-config](https://code.claude.com/docs/en/auto-mode-config) for the current
semantics of `autoMode.classifyAllShell`, of the prose `autoMode.allow` exceptions, and of which
settings scopes the classifier reads `autoMode` from; never infer them from this file, and never
assume a prose entry guarantees a given command runs. What the lane requires is only the outcome:
a configuration under which this plugin's bundled scripts, invoked in the path forms this file
mandates ([Guarded Mutation Wrappers](safety-wrappers.md#guarded-mutation-wrappers)), run without a denial. The operator confirms the effective
configuration with `claude auto-mode config`.

**A denied gate is never downgraded to weaker evidence, and the gate says so itself.**
`babysit-readiness-gate.sh` emits exactly one `READINESS_*` line on stdout on **every** run that
attempts a check, failure paths included. The sole exception is the help form (`--help` or its
`-h` alias, which share one branch), which prints usage and
exits 0 with no verdict; that form is not a check run, it is the non-mutating setup canary
([`skills/setup/SKILL.md`](../../setup/SKILL.md) "Lane-script & GraphQL reachability").
`READINESS_UNPROVEN reason=<bad-args|identity-unresolved|prereq-missing|comments-unreadable|checklist-unreadable|fetch-failed> pr=<n>`
is a third verdict alongside `READINESS_OK` and `READINESS_BLOCKED`, and it means readiness was not
proven. Readiness is declared by quoting the verdict line verbatim in the iteration report
([loop.md](loop.md) §5.5), so a readiness claim with no verdict line to quote is unproven on its
face. That is both the mechanical half of this rule and its limit: a gate the harness never let run
cannot report its own non-invocation, which is why the quoted-verdict requirement lives on the
report rather than inside the script.

When readiness is not gate-proven, whether an emitted `READINESS_UNPROVEN` or a call the harness
denied outright, `mergeStateStatus`, the check rollup, or any other live `gh` state a worker reports is
NOT a substitute verdict: it misses exactly the cross-checks the gate exists to run (dependency
author, unprotected base, self-login exemption, head match). Report that PR as **readiness
unproven**, quoting the verdict line when there is one and naming the exact command attempted when
the harness blocked the call, and surface the prerequisite above once for the cycle rather than
re-attempting the call per PR. Pinned-Command Degradation below covers the denied-*mutation* case;
this clause covers the denied-*check* case, which has no ready-to-execute handoff precisely because
nothing was ever proven ready.

### Pinned-Command Degradation

When the runtime denies a guarded mutation that this skill's own gate already proved ready,
degrade that one PR to the same outcome default (safe) mode reports for a ready PR: mark it
**"ready, awaiting human execution"** and surface the exact, fully-argument-pinned command for the
operator to run, in the `scripts/`-path wrapper form ([Guarded Mutation Wrappers](safety-wrappers.md#guarded-mutation-wrappers)), which runs the
wrapper with every guard intact. The case is distinguishable because the wrapper itself never ran,
so there is no wrapper exit code and no `blockers` output to react to. Never surface a workaround,
and never a raw-Python re-spelling of the command that would dodge the wrapper's guards and the
narrow allow rule.

For a merge:

```text
gh pr checks 42 -R owner/repo --required && bash "<plugin-root>/scripts/source-control-babysit-merge" owner/repo#42 --allowed-owners <watched-owners> --self-logins @me,<self-logins> --merge --expected-head <post-push-head-sha> --method <merge-method> --extra-dependency-manager-logins <extra-dependency-manager-logins> --review-bot-logins <review-bot-logins> --review-settle-minutes <review-settle-minutes> --state-dir <state-dir>
```

When the autopilot merge tier is enabled, this degraded handoff carries the tier flags too:
surface the enabled-path command from [Autopilot Merge Tier: Enabled-Path Mechanics](safety-merge-lanes.md#autopilot-merge-tier-enabled-path-mechanics), not this
flagless base form, so the operator's manual merge is held to the same tier criteria the blocked
gate would have enforced.

For a thread resolve, never surface a bare `--autonomous` or `--include-human` resolve: both
re-fetch the live thread list and re-evaluate every eligible thread at execution time, so an
unpinned command could resolve a thread this run never vetted, one opened or changed after its
assessment. Pin each vetted thread individually (the wrapper accepts exactly one `--thread-id`
per invocation; issue one pinned command per thread) with the thread-pin pair rule in [safety-wrappers.md](safety-wrappers.md):

```text
bash "<plugin-root>/scripts/source-control-babysit-resolve-thread" owner/repo#42 --allowed-owners <watched-owners> --extra-bot-logins <extra-bot-logins> --self-logins @me,<self-logins> --own-pr-lane-logins <lane-logins> --autonomous --resolve --thread-id <id> --expected-comment-count <n> --expected-last-updated <ts>
```

for the unattended-worker case (`--own-pr-lane-logins` omitted when `babysit_lane_logins` is unset), or

```text
bash "<plugin-root>/scripts/source-control-babysit-resolve-thread" owner/repo#42 --allowed-owners <watched-owners> --extra-bot-logins <extra-bot-logins> --self-logins @me,<self-logins> --resolve --include-human --thread-id <id> --expected-comment-count <n> --expected-last-updated <ts>
```

for the autopilot case. This degradation is a successful, material finding to report, not a
failure and not a blocker to resolve. Continue the rest of the queue exactly as if the mutation
had been refused by the wrapper's own gate. Hand off the pinned command and move on: the
no-background-monitor clause (Worker Contract, [orchestration-workers.md](orchestration-workers.md#worker-contract)) governs this point too, so a
harness-blocked merge is never a reason to arm a watch that sits waiting to retry it. When this
agent (or the operator) later checks
whether a deferred command actually acted, parse the JSON `action` field per [Guarded Mutation
Wrappers](safety-wrappers.md#guarded-mutation-wrappers), never the exit code alone, before treating the thread as cleared or the merge
as done and re-running the gate.

## Never Do Automatically

- Merge in default (safe) mode, or merge through any path other than the pinned merge wrapper's
  gate. Worker and autopilot merge only a PR that gate proves 100% ready.
- Generate an approving review to satisfy a required-review ruleset, or merge on a review the
  fleet produced itself, **except** under the autopilot merge tier, a deliberate, config-gated
  opt-in that is off by default. It engages only when the operator sets
  `babysit_autopilot_merge_tier`; enabling that flag is a separate, announced operator step,
  never a default and never a side effect of another change. When the tier is enabled, a second
  bot account (author ≠ approver) runs a **genuine**
  review pass and submits an approving review **only when it is clean**, and the pinned merge
  wrapper's `--autopilot-merge-tier` gate then merges **only when every criterion holds**, each
  enforced deterministically:
  - required checks green, including the review workflow, with the base ruleset satisfied
    (`mergeStateStatus` CLEAN, and the ruleset itself is never bypassed);
  - the PR is issue-linked (carries a closing-issue reference);
  - the PR is authored by a configured pipeline lane;
  - no human `CHANGES_REQUESTED`, no human blocking comment, no unresolved review thread;
  - no configured do-not-merge label is present;
  - the PR's linked issue carries no unratified `Decision defaulted` marker. The triage lane
    records a defaulted (maintainer-vetoable) decision only as a
    `Decision defaulted: X — veto before merge` issue comment, invisible to the gate, so the
    default rides into an autopilot
    merge only once a maintainer has **ratified** it: a human `OWNER`/`MEMBER` comment posted
    after the marker carrying an explicit ratification signal, a closed, whole-word token set
    (`ratify`/`ratified`, `approve`/`approved`, `confirm`/`confirmed`), and not a
    withheld-approval negation (`not approved`, `cannot approve`). All maintainer comments
    after the marker are scanned and the **latest decisive signal wins**: a ratification token
    ratifies, while a revocation reusing the veto vocabulary (`not approved`, `do not merge`)
    re-holds, so a maintainer who ratifies and then revokes holds the PR. Matching is strict and
    fail-closed: an unrelated maintainer comment, a signal appearing before the marker, a
    ratify/revoke tie at the same timestamp, an unratified marker, or an issue whose comments
    cannot be read all hold the PR;
  - the approving review is by a **distinct bot identity** (author ≠ approver) and was
    submitted against the **live head** (head SHA unchanged since review), pinned as always by
    `--expected-head`.

  Any criterion failing falls back to the base behavior: the PR is reported on the human
  merge-ready list. The tier never routes around the gate and never rubber-stamps: the bot
  review is a real review pass, and the ruleset stays meaningful. Absent the enable flag this
  tier does not exist and the first bullet governs unchanged.
- Enable auto-merge ([Merge lane: no auto-merge](safety-merge-lanes.md#merge-lane-no-auto-merge)). Armed, a review round landing after it
  can merge ahead of AI review or leave the PR unmergeable while the lane has
  already moved on. Otherwise merge synchronously against a `ready: true` merge-gate run, or
  report the PR as merge-ready and leave it in the queue.
- Force-push.
- Rebase or force-update a PR branch as freshness maintenance.
- Change GitHub settings by hand.
- Post more than one review-trigger comment for the same head SHA.
- Auto-fix human feedback, or resolve a human-authored thread, outside autopilot's
  addressed-thread widening.
- Resolve any thread over a live, unaddressed finding.
- Make broad refactors just to satisfy a narrow bot comment.

## Human Comments

Classify every human comment, reply with evidence per the shared review discipline
(`<plugin-root>/reference/review-discipline.md`), and surface it in the report. Never
auto-fix human feedback, and never resolve a human-authored thread, outside autopilot's
addressed-thread widening. Stop-and-ask conditions: `feedback.md`, "Human Feedback".

## Comment Policy

Beyond the classification replies and follow-ups the shared review discipline requires, prefer
commits and concise reports over additional GitHub comments. The one-shot review-trigger comment
(`review-trigger.md`, when configured) is the only other proactive comment. Never impersonate
another tool or identity in a comment.
