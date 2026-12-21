# Safety Rules: Async Merge, Merge Lanes, and Autopilot Tier

## Contents

- [Async Merge Path](#async-merge-path)
- [Lane-pinned merge authorization: report, don't re-pin](#lane-pinned-merge-authorization-report-dont-re-pin)
- [Merge lane: no auto-merge](#merge-lane-no-auto-merge)
- [Security/P1 escalation has no exception; the pre-escalation resolver is bound by it too](#securityp1-escalation-has-no-exception-the-pre-escalation-resolver-is-bound-by-it-too)
- [Autopilot Merge Tier: Enabled-Path Mechanics](#autopilot-merge-tier-enabled-path-mechanics)

Companion to [safety.md](safety.md) and [safety-wrappers.md](safety-wrappers.md). See also [safety-unattended.md](safety-unattended.md) for `--unattended` merge policy, harness permissions, and never-do/comment policy.

## Async Merge Path

A ready PR merges through GitHub's async merge API ([GitHub](../../../reference/providers/github/babysit-prs/safety.md#cli-merge)): a `PUT` to the PR's `merge-async` endpoint, then a `GET` on the request's UUID.

- **Which API.** Async when the base is the default branch, or when
  the PR is a native stack member under `--stacked-prs`, the bottom layer on any trunk included:
  GitHub documents the async API as the required API for merging a stacked PR. Any other base keeps
  the CLI merge (the forge CLI's merge command, [GitHub](../../../reference/providers/github/babysit-prs/safety.md#cli-merge)), and so does every `--auto` arm: the async API has no auto-merge form. Without
  `--stacked-prs` the gate never reads stack membership, so a bottom layer on a non-default trunk
  goes to the CLI merge, which GitHub refuses for a stacked PR; that fails closed. On the default
  branch a 404 from the endpoint (a host that lacks it) falls back to the CLI merge with the same
  pin; a stack member has no other API and holds. A base that requires a merge queue never uses the
  async API: see **Merge queue** below.
- **Request.** `sha` is always the head the gate just evaluated: `--allow-unpinned-head` waives only
  the `--expected-head` argument, never the pin, and the CLI merge carries the same head as
  `--match-head-commit`. `merge_method` is sent, `merge_action` is `direct_merge`, and
  `bypass_rules` is always `false`. No
  API-version header is sent: the endpoint is documented under the default version as well.
- **Result.** The gate polls for up to 90 seconds, at the 90-second wait cadence; a 200 means already merged or already queued. A
  409 means a request is already pending, possibly another actor's. When its body states that
  request's `expected_head_sha` or `merge_action`, each must equal this run's pin and action;
  otherwise the gate does not poll it, reports it as `merge.conflictingRequest` with exit `10`, and
  records it as pending, since it can still merge. A reported merge is confirmed by reading the PR
  back, merged and at the pinned head: a contradiction is not counted; a merge at another head
  reports `merged: true`, `merge.mergedHead`, and exit `10` for a human; a failed read reports
  `merged: false`, `mergeUnconfirmed: true`, and exit `10`, so re-run the read-only check rather
  than call it merged. A 400 is basic PR state only: GitHub does not evaluate rules when it accepts
  the request, which is why the readiness gate always runs first.
- **A request still pending at the bound stays live.** GitHub documents no route to cancel one, so
  it can still merge after a hold appears that would refuse a new request. The gate records its UUID
  under `--state-dir` and every later run, read-only or merging, reads it first: while it is
  pending, or cannot be read, the run reports `action: merge-pending` with that hold first in
  `blockers`, exit `10`, and sends nothing. A record whose request id is not GitHub's UUID shape is
  corrupt: it is never put in an API path or cleared, and holds the same way until a human inspects
  it. A finished request, or one GitHub no longer returns (404; GitHub keeps a result 24 hours
  after its latest update), clears the record and shows as `pendingMergeRequest`; the gate keeps no
  local age limit of its own. A `merge.report-only` unattended run reads the record but leaves it
  as it was, so the live run that dispatches the post-merge full run still finds it. A request that finished merged is first checked against every head
  the gate evaluated, the PR's and, for a stack, each lower layer's, recorded with it
  (`pendingMergeRequest.verification`). A mismatch puts an escalation first in `blockers` with exit
  `10`; heads that cannot be read back keep the record, hold the same way, and are re-checked next
  run. When every head matches, the run reports the merge even though the gate now reads a closed
  PR: `merged: true`, `ready: true`, empty `blockers`, `merge.source: pendingMergeRequest`, exit
  `0`, with `action` unchanged. Report a merge-pending PR as "merge may still land", never as held. Without `--state-dir`
  nothing is recorded and a later run cannot see the request, so `--state-dir <state-dir>` rides on
  every merge form.
- **Merge queue.** A default-branch base that requires a merge queue is no longer a blocker. Once
  every other condition holds, the merge enqueues (`action: enqueue`) through the forge's enqueue
  mutation, pinned to the evaluated head and never jumping the queue
  ([GitHub](../../../reference/providers/github/babysit-prs/safety.md#enqueue)). It is one call with
  no request id and no poll: it succeeds only when the forge returns the new queue entry
  (`merge.mergeQueue`), and anything else holds with exit `10`, records nothing, and tries no other
  API. `enqueued` is not a merge: the entry is recorded under `--state-dir`, and a later run reads
  it back as queued, merged at the pinned head, or dequeued. Enqueueing is a merge, so only a tier
  that may merge enqueues, and auto-merge is never armed over a queue. A queue on any other base
  keeps the hold.
- **A CLI merge the queue took.** The CLI merge adds a PR to the queue on any base that has
  one, `--auto` or not, and exits `0` ([GitHub](../../../reference/providers/github/babysit-prs/safety.md#a-cli-merge-the-queue-took)), so a queue the branch-rules read did not report would read
  as a merge or an arm. After every successful CLI merge the gate reads the PR's queue state
  back over GraphQL. In the queue, it reports `action: enqueue`, `enqueued: true`,
  `autoMergeEnabled: false`, `merged: false`, and `mergeQueue` with the entry's `state` and
  `position`. Not yet in the queue but armed to enter it, it stays `action: auto-merge` with
  `mergeQueue.entersWhenReady: true`. Neither queued, armed, nor merged, the read may simply
  trail the merge; the gate reads that GraphQL-only state once, per the
  [API budget](../../../reference/providers/github/README.md#api-budget), and unseen, it reports `action: merge-pending`, `ready: false`,
  `mergeQueue.unconfirmed: true`, and exit `10`, and records the success under `--state-dir` as
  an unconfirmed queue entry. A base without a queue keeps the report it had; a failed read keeps
  it too and names the failure in `merge.queueReadError`.
- **A queued PR is confirmed on later runs.** With `--state-dir`, an enqueue from either path is
  recorded with the vetted head, and every later run reads the entry first. Still in the queue: the
  run reports `action: merge-pending`, `enqueued: true`, and `mergeQueue`, with the queue hold first
  in `blockers`, exit `10`, and sends nothing. Merged: the head is checked as for a pending
  request, and a match reports `merged: true` from `pendingMergeRequest`, exit `0`. Out of the
  queue unmerged: the run reports `dequeued: true` with that hold first in `blockers`, exit `10`,
  clears the record, and the next run gates it again. Armed to enter the queue, it holds as merge
  pending with `mergeQueue.entersWhenReady: true`. An unreadable queue keeps the record and holds
  as merge pending. An unconfirmed entry that reads back queued, armed, or merged is confirmed and
  reported that way; one still unseen holds as merge pending with `mergeQueue.unconfirmed: true`,
  sending nothing, and the second later run that finds it unseen reports it `dequeued`.
- **Stacks (`--stacked-prs`).** Only a native stack qualifies: the PR's REST `stack` object. A PR
  merely based on another PR's branch keeps the non-default-base hold. The layer is judged against
  the stack's trunk, every open layer below it runs the same gate pinned to the head the stack
  listing reports, and the chain must link each layer to the head of the one below and the lowest
  to the trunk. A blocker on any layer holds the whole merge, and under `--auto` so does a layer's
  missing AI review check. A trunk that requires a merge queue holds. The request's `sha` pins the
  top layer only, so the gate re-reads the stack immediately before the request and refuses if any
  open lower layer was pushed, added, or closed since evaluation. After a reported merge it checks
  that every lower layer merged at the head it evaluated; a mismatch reports
  `stackVerification.verified: false` with exit `10` (`merged` stays true) and goes to a human. A
  request that completes in a later run gets the same check from its pending record. What remains
  is the window from the request to its completion: a lower-layer push in that window is not pinned
  by GitHub and lands unvetted, caught only after the fact. `--stacked-prs` therefore assumes only
  trusted actors can push to the lower layers' branches; leave it off where anyone else can.

**Claim, basis, as of, recheck:** the endpoint's request fields, statuses, a pending request's
`details` (`expected_head_sha`, `merge_action`), 409, 200, and 400 semantics, its 24-hour result
retention, the absence of any route to cancel a request (the page documents only the `PUT` and the
`GET`), its listing under the default API version, and its inclusion of every open downstack PR,
[merge a pull request asynchronously](https://docs.github.com/rest/pulls/pulls?apiVersion=2026-03-10#merge-a-pull-request-asynchronously)
and [async merge API GA](https://github.blog/changelog/2026-10-01-github-async-merge-api-generally-available/);
stack membership, trunk rules, and merge behavior,
[about stacked pull requests](https://docs.github.com/en/pull-requests/get-started/about-stacked-prs)
and [stacked pull request endpoints](https://docs.github.com/en/rest/pulls/stacks); 2026-10-02.
Recheck when a `gh` release adds an async-merge command, when either REST page changes a status or
field, or when stacked pull requests leave public preview or GitHub announces merge-queue support
for stacks.

- **Pointer**: when you need the CLI merge's merge-queue behavior or the GraphQL queue fields the
  gate reads back, read the
  [GitHub provider file](../../../reference/providers/github/babysit-prs/safety.md#a-cli-merge-the-queue-took),
  which points to the upstream sections.

## Lane-pinned merge authorization: report, don't re-pin

A single-PR merge-capable invocation dispatched by `source-control:babysit-loop`'s rung partition,
at **any** merge-capable tier, worker and autopilot alike, carries the lane's **partitioned head
SHA** as its merge authorization, supplied in the invocation brief: the merge gate's
`--expected-head` is that partitioned head, never a fresher head this invocation picked itself. The
lane's partition checked exactly that head (not held as C5 untrusted provenance, at a merge-capable rung);
its verdict covers that head only, so a worker push that moves the head off the pin is not a cue to
re-pin. It is the end of this invocation's merge authority. The pinned gate's
head-match refusal enforces the boundary deterministically; the invocation reports the new head and
stops, and the lane reruns its partition on the post-push diff before any merge-capable
re-invocation (`babysit-loop/SKILL.md`, Cycle shape step 3, "The verdict authorizes a head SHA, not
the PR"). Every other invocation of this skill re-pins to the vetted post-push head exactly as
Autopilot step 3 describes.

## Merge lane: no auto-merge

A lane-pinned invocation (above) merges only through the merge gate's `--unattended --merge`
([Unattended Merge Path](safety-unattended.md#unattended-merge-path)), which refuses `--auto` and disarms an auto-merge it finds armed. Where
the repository does not configure that path, the gate refuses and the invocation reports the PR
merge-ready for a human. The lane's partition has already withheld C5 PRs, and no other work class is
compared with the rung. A C5 (untrusted-provenance) PR the
work lane opens carries the `do-not-merge` label the lane sets for untrusted provenance and waits
for the user; it is never handed to this invocation.

The AI review checks are the names the `review_lane_checks` setting gives each lane's `merge`
entries (`claude-review:merge=<name>`, `claude-security-review:merge=<name>`), read by
`babysit_merge_settings.py` from the operator's own user or managed settings and never from a file
a pull request can edit. A name holding ` / ` matches only the whole check name; a bare name
matches a check's last job segment under any caller, so a job segment two lanes share belongs only
under its caller prefix. Unset, a lane names no check and the merge gate holds on it. Check names
are `<caller job name> / <reusable job name>`: the caller's display name, or its job id where it
sets none, then the reusable workflow's job.

- **Pointer**: when a lane check name in a rollup does not match the gate's, fetch the job names
  of the reusable review workflows in the repository the target's `review_lane_producer_repo`
  names (`docs/conventions/source-control.yaml`;
  [config-resolution.md](../../../reference/config-resolution.md#yaml-keys-docsconventionssource-controlyaml)),
  and the caller job ids in the target repository's own `.github/workflows/`, live. Unset, read
  the target's caller workflows and the reusable workflows their `uses:` lines name.
- **As of**: 2026-10-04
- **Recheck trigger**: a producer-repository release that renames or adds a job in either
  reusable, or a change to a lane caller's job id.

To retry an AI review check that failed on a rate limit (HTTP 429), rerun the whole workflow run
([GitHub](../../../reference/providers/github/babysit-prs/safety.md#rerun-a-lane-run)), never only its failed jobs. A failed-jobs rerun
reruns the failed `-status` job alone, which re-reads the cached rate-limit output of the `review` job that succeeded and
fails again.

A `--merge` run the gate holds does that rerun itself (`aiReviewReruns` in its JSON), only when all
of these hold: the failed check is an AI review check on the pinned live head of an open, non-draft
PR, or of a stack layer below it that the gate evaluated; the Actions job its `details_url` names
emitted that check (the job's own check-run id, name and workflow match the check, and the check's
id when the rollup carries one); its check run carries a failure annotation the review evidence
accepts a second attempt after and the gate reruns (`GATE_RERUN_CLASSES` in
`babysit_review_evidence.py`): a lane-outcome record of class `rate-limit` or the lane's
`failure-class=rate-limit` line, that lane's publish-review
`failure-class=publish-failed` line on GitHub's API rate limit, or that lane's publish-review
`failure-class=install-failed` line (the runner isolation or the Claude Code CLI install failed
before the review ran); for a `rate-limit`, its job finished at least five hours ago; for a
`publish-rate-limit`, at least one hour ago; an install failure is rerun at once; and the run is on
its first attempt. Five hours is the plan's session-limit window, so that window has reset whenever
it started. A weekly limit outlasts it, and the rerun then fails again and stays failed, because an
attempt above one is never rerun: at most one gate rerun per check per head. For a `publish-rate-limit`, the gate waits one hour
after the job finished, not the plan window (our decision; read the installation pool's reset under
[Primary rate limit for GitHub App installations](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api#primary-rate-limit-for-github-app-installations)).
A check carrying several of these classes waits the longest delay among them. An install failure,
often a slow package mirror, has no window to wait out. Any other failure class is never rerun, even
beside one the gate reruns, and a check-only run never reruns. The rerun only restarts the
review; the PR still merges only once the check reports SUCCESS. The review evidence also binds a
second attempt after the lane's own `<lane>: failure-class=auth:` failure line (a rejected
credential, which left no verdict), but the gate never starts that rerun: a person or session reruns
it once the secret is fixed, since a rerun before then would spend the one attempt. A spent key
already reports as `rate-limit`. It also binds a second attempt after a kill switch stopped the
first: the caller's `check-kill-switch` job succeeded with its lane's `a kill switch stops this review (`
(or `security review (`) notice, and the first attempt has no lane job, so the review never
started. The gate never starts that rerun either, since it cannot read the switch: ci-status asks a
person to rerun the run once the switch is off. The same holds after the upstream-status gate
stopped the first attempt (class `upstream-degraded`): the caller's `check-kill-switch` job failed with
its lane's `an upstream outage stops this review (` (or `security review (`) error and the first
attempt has no lane job. The gate never starts that rerun; the lost-run reconciler reruns the
run's failed jobs once GitHub Actions is operational and the upstream gate would let it run. A first
attempt the evidence classifies as `NO_OUTCOME` or `TIMEOUT` (`babysit_review_evidence.py`)
binds a second attempt only when the lane posted nothing on the head, by the lost-run rule below.
The gate never starts that rerun: a defect in the lane, or a spent credential, fails every run
until it is fixed.

The gate also reruns, at once and under the same head, job and attempt rules, an AI review check
whose run an outage lost: its job and the run's first attempt concluded `cancelled` or `timed_out`
(`LOST_CONCLUSIONS` in `babysit_review_evidence.py`, the lost-run reconciler's `LOST`, which also
holds `startup_failure`). A run that never started leaves no job and no check, so the gate finds
none to rerun. A lost run that already reached its side effect is left to a person: its job
carries the lane's completion record, or the PR has that lane's reviewed-head marker for the head
created or rewritten since the run started, or another lane comment created since then. The lane
edits one marker in place, so a rewrite counts by the comment's edit history, and an edit time or
history that cannot be read counts as posted. The review evidence binds a second attempt
after a lost first attempt, of any `LOST_CONCLUSIONS`, by the same rule, between the two attempts'
starts and reading the lane's review threads too; a lane job that ended on its own judged the head,
so it binds none. The lost-run reconciler still reruns no review run.

- **Pointer**: the lane-outcome record contract in ci-workflows
  [`docs/lane-outcome.md`](https://github.com/melodic-software/ci-workflows/blob/main/docs/lane-outcome.md),
  the `report-lane-outcome` failure-class classifier and reporter in ci-workflows
  [`.github/actions/report-lane-outcome/classify.cjs`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/report-lane-outcome/classify.cjs)
  and
  [`.github/actions/report-lane-outcome/report.cjs`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/report-lane-outcome/report.cjs)
  (replacing retired `.github/actions/publish-review/publish.cjs` and `pr-review-cli.yml`,
  ci-workflows [#893](https://github.com/melodic-software/ci-workflows/pull/893)),
  the rate-limit messages in GitHub's
  [rate limits for the REST API](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api),
  and the session window under "What happens when you hit usage limits" in
  [Using Claude Code with your Pro or Max plan](https://support.claude.com/en/articles/11145838-using-claude-code-with-your-pro-or-max-plan).
- **As of**: 2026-10-27
- **Recheck trigger**: a ci-workflows release that renames the `rate-limit` or `install-failed`
  class token or changes publish-review's failure line, a change to GitHub's rate-limit messages, or a change to the
  plan's session-limit window.

Babysit never arms auto-merge, because `ci-status` is the only required check and does not wait
on the review workflows, so an armed auto-merge could merge before AI review posts. None of these
enables it: the merge lane, a Worker Contract subagent ([orchestration-workers.md](orchestration-workers.md#worker-contract)), a work-items worker
lane, a standalone invocation of this skill. `/source-control:pull-request` arms `--auto` only
pinned to a head on which that gap is closed: after the user approves the merge, or under its
[merge after AI review](../../pull-request/reference/merge.md#421-merge-after-ai-review) rules
(both AI review lanes passed on the pinned head, no unresolved thread, a merge-risk rating where
required). It never arms at `ready`, disarms before any push, and re-arms only after the reviews
pass on the new head. A repository's own merge pipeline can also arm its lane pull requests
natively (claude-code-plugins: `on-pull-request-merge.yml`, through ci-workflows'
`merge-pull-request.yml` workflow).

A push by a writer leaves an auto-merge armed (by a person, `/source-control:pull-request` or a
merge pipeline), and the new head would merge on `CI Status` alone.
Verified 2026-09-26 against GitHub's [Automatically merging a pull request](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/incorporating-changes-from-a-pull-request/automatically-merging-a-pull-request),
which disables auto-merge only when "someone without write permissions pushes new changes to the
head branch or switches the base branch". Recheck when that page names another event that disables
auto-merge, or a GitHub changelog entry changes auto-merge behavior on push.
So every babysit push path disarms it: `refresh_pr_branch.py` before updating the branch,
`lane_push` before and after each lane push in [loop.md](loop.md), and in
[orchestration-workers.md](orchestration-workers.md) the fix worker (Worker Contract and Worker Prompt Template)
and the orchestrator's conflict-resolution push (Orchestrator Contract) before and after pushing.
A writer outside these paths that moves the head ref without disarming leaves the new head free to
merge natively (see the post-merge residuals).

## Security/P1 escalation has no exception; the pre-escalation resolver is bound by it too

Escalating a security/P1 thread instead of resolving it holds in every tier and every mode,
autopilot and `--independent-resolver` included. The resolve wrapper refuses a severity-flagged
thread under `--autonomous` and `--independent-resolver` (`--independent-resolver` in [safety-wrappers.md](safety-wrappers.md), "the
security/P1 bright line, because this is still an unattended path"); a vetted pinned `--resolve
--thread-id` and autopilot's `--resolve --include-human` apply no severity screen, so there the
escalation rests on the agent ([independent-resolution.md](independent-resolution.md)). The loop-lane convention's one named
paired-argument exception (§1) widens the **merge rung** for a single run; it never widens the
severity bright line, and reading it as an exception to this rule would describe an unreachable
path.

What the paired-argument invocation *does* unlock is the pre-escalation resolution dispatch, and
that path is this narrow:

- **Only one dispatch path.** The `source-control:babysit-loop` explicit-`autopilot` pre-escalation
  resolver, the subagent that lane dispatches when a caller typed both the literal `autopilot`
  tier argument and the dedicated raise argument `--merge c3-this-run` on that invocation's own
  line. No other invocation of this skill, at any tier, ever reaches it. The
  orchestrator-side independent resolution dispatch
  ([`independent-resolution.md`](independent-resolution.md)) is **not** a second path to it: the
  wrapper's severity bright line refuses a security/P1 thread on that route
  (`skipped-severity-marked`), so it escalates.
- **Only a fresh, independent context.** The dispatch must share no conversation history with
  whatever produced the PR or previously replied on the blocking thread (the convention's §3
  independence requirement). A continuation of the authoring session, or a re-invocation of the
  subagent that already commented on the blocker, never qualifies, regardless of what it claims
  about itself. This is a contract on how the lane dispatches, not a credential the dispatch
  presents: a run that cannot establish it is fresh escalates.
- **Only through these wrappers.** The resolution runs through the guarded-mutation path in [safety-wrappers.md](safety-wrappers.md),
  with every pin, refusal, and JSON-parse rule intact. The dispatch changes who may attempt the
  resolution, never what the wrappers permit, which is exactly why the severity refusal above
  still lands on it.
- **Never anything else.** It does not widen what counts as genuinely "addressed", never applies
  to a PR outside the rung partition (C5 untrusted-provenance, or any other PR outside the
  merge-eligible set), and never substitutes for escalation when the resolution is unresolved or
  the resolver is uncertain.

## Autopilot Merge Tier: Enabled-Path Mechanics

Reachable only while `babysit_autopilot_merge_tier` is enabled; absent that flag none of this
section applies and autopilot merges through the base path. This is the single home for the
enabled-path merge command that autopilot's step 3 in `SKILL.md` points at, so the base and
enabled-tier merge paths never drift apart. The tier is off by default; enabling it is a separate
announced operator step.

- **Enabled-path merge command.** After the worker's final push and a fresh post-push snapshot
  (or the exact pushed commit, vetted), merge on that post-push head by layering the tier flags
  onto the base gate command. This is the *only* autopilot merge path once the tier is enabled,
  never the four-flagless base command, which would ignore every tier criterion:

  ```text
  gh pr checks N -R owner/repo --required && bash "<plugin-root>/scripts/source-control-babysit-merge" owner/repo#N --allowed-owners <watched-owners> --self-logins @me,<self-logins> --merge --expected-head <post-push-head-sha> --autopilot-merge-tier --lane-logins <lane-logins> --approver-bot-logins <approver-bot-logins> --block-labels <merge-block-labels> --extra-dependency-manager-logins <extra-dependency-manager-logins> --state-dir <state-dir>
  ```

  The umbrella `--autopilot-merge-tier` is fail-closed: it refuses (exit `3`) unless
  `--lane-logins` and `--approver-bot-logins` are supplied and the effective block labels are
  non-empty, and any of those three flags without the umbrella is a usage error (exit `2`).
  `--block-labels` is the deprecated `userConfig` fallback: omit it when `babysit_merge_block_labels`
  is unset and the target repository declares the key, and the gate refuses (exit `3`) when neither
  source supplies a label. Add `--method <merge-method>`,
  `--extra-dependency-manager-logins <extra-dependency-manager-logins>`, and the review-settle pair
  `--review-bot-logins <review-bot-logins> --review-settle-minutes <review-settle-minutes>` when
  configured, exactly as for the base merge readiness gate in [safety-wrappers.md](safety-wrappers.md) (omit each when its value is empty
  or a literal unexpanded token; omit the settle pair as a pair, never one half), and
  `--stacked-prs` when `babysit_stacked_prs` is `true`.

- **Second-account approve mechanic.** The approving review the gate's distinct-bot criterion
  requires is submitted out-of-band by the agent. The gate only verifies one exists on the live
  head and never creates it. Bind a **distinct** identity (one of the `<approver-bot-logins>`
  accounts, never the PR author or a lane identity), run a **genuine** review pass, through a
  review skill/plugin when one is enabled and otherwise an equivalent thorough manual review (this
  skill declares no review-plugin dependency; the gate requires only that the resulting approval
  exists on the live head, not that a particular tool produced it), and only when that pass is
  clean submit the approval under that identity:

  ```text
  # portability-ok: test_skill_contract.py pins this approve command in the spoke
  GH_TOKEN=<approver-bot-token> gh pr review owner/repo#N --approve --body "<clean-review-summary>"
  ```

  <!-- portability-ok: test_skill_contract.py pins the gh auth switch form in the spoke -->
  `gh auth switch --user <approver-login>` before a plain `gh pr review … --approve` is the
  equivalent when the approver is a persisted gh account rather than a bound token. Submit on the
  live head so the gate's head-unchanged-since-review pin (`--expected-head`) still holds; any
  push after the approval invalidates it and the review pass must be re-run against the new head.
  Never approve on an unclean pass, and never under the author or a lane identity. Either
  collapses author ≠ approver and the gate refuses the merge fail-closed.

- **Review-workflow requiredness precondition (enabling).** Enable the tier only on a base branch
  whose ruleset makes the review workflow a **required status context** *and* whose review workflow
  always runs to a non-skipped conclusion on every PR to that base. The gate proves the review ran
  solely through `mergeStateStatus == CLEAN`, which guarantees only that *required* contexts passed;
  a review workflow that is present but not required can be absent, skipped, or failing while the PR
  still reads CLEAN, so the gate could green-light a merge the review never actually gated.
  Requiredness is necessary but not sufficient: a conditionally-skipped review job can report a
  `SKIPPED` conclusion that is counted as a passing state, so a required-but-skipped review still
  reads CLEAN without having run. Requiring the review workflow therefore closes that hole
  deterministically *only when* it cannot conditionally skip on the paths or conditions the tier's
  PRs hit. It must always execute and produce a non-skipped result on the pinned head. Where the
  review workflow is not a required context, or can skip on those PRs, do not enable the tier: this
  is an operator enabling precondition, verified before the flip, not something the merge gate can
  self-enforce.

- **Bot-review precision precondition (enabling).** Enable the tier only after the fleet's bot-review
  lane has demonstrated recorded precision over a sustained window, the same earned-promotion trigger
  ADR 0002 sets for flipping an advisory review lane to a blocking gate. The tier lets a
  fleet-produced approval satisfy a required-review ruleset, which promotes that lane from advisory to
  merge-deciding, so it is earned on that same evidence bar: precision proven over a sustained window
  and ratified as a reviewed change citing that evidence. It is never a calendar flip, and operator
  discretion alone is insufficient. Absent a recorded precision window for the reviewing bot, do not
  enable the tier. The requiredness precondition above governs whether the review workflow ran; this
  one governs whether its verdicts have earned the authority to stand in for a human approval, and
  like requiredness it is an operator enabling precondition the merge gate cannot self-enforce.
