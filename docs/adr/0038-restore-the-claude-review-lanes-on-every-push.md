# Restore the Claude review lanes on every push, beside the seat layer

- Status: superseded by [ADR 0148](0148-adopt-composable-ci-workflows-factory-architecture.md)
- Date: 2026-09-24
- Supersedes, for this repository: ADR 0037's decision 2 (both OAuth lanes retire) and the
  consequences that follow from it, and ADR 0002's once-per-PR trigger set. ADR 0037's seat layer
  (decisions 1 and 3 to 8) stands unchanged.
- Superseded in part by `.github/workflows/pr-review-hosted.yml` and
  `.github/workflows/pr-review-security-hosted.yml`: Decision 3's `cancel-in-progress: true`
  (both callers set `false`, so a newer push waits for the running review), the second 2026-09-24
  addendum's "both callers pass only `runner`" (neither takes a runner input), and the 2026-10-02
  addendum's Decision 2 (both pass `docs-only-paths: ''`, so a documentation-only scope is
  security-reviewed too). The per-push trigger stands.

## Context

The operator requires a code review and a security review on every pull request, visible in CI.
"Mandatory" here means a review runs on every pull request and a failed review shows red. When this
record was written it did not mean a review blocks a merge; it does now, through `ci-status` (see
the 2026-10-30 addendum).

This rule is the operator's. Anthropic does not document review on every pull request as a
requirement. Its launch post says it runs Code Review "on nearly every PR at Anthropic"
(correlate with <https://claude.com/blog/code-review>, fetched 2026-09-24); the product docs set no default
trigger, leaving an Owner to pick once, every push, or manual per repository
(<https://code.claude.com/docs/en/code-review>, fetched 2026-09-24); and Boris Cherny's Steps of
AI Adoption says "Automated code review and security review are on by default"
(<https://claude.ai/code/artifact/bfdfaef9-bc62-4dfe-ba9e-c58a26c9accf>, fetched 2026-09-24).
Recheck these three when the Code Review docs name a default trigger or Anthropic states review on
every pull request as a requirement.
What Anthropic does document is that its reviews do not gate a merge:

- The managed Code Review check run "always completes with a neutral conclusion so it never
  blocks merging through branch protection rules" (code-review page above).
- `anthropics/claude-code-security-review` never fails its job on findings: its `action.yml`
  exits non-zero only when the API key is missing, downgrades a scanner failure to a warning,
  and reports findings as a count and PR comments
  (<https://github.com/anthropics/claude-code-security-review/blob/main/action.yml>, fetched
  2026-09-24).

Both lanes authenticate with the org-shared `CLAUDE_CODE_OAUTH_TOKEN`. Anthropic's GitHub Actions
doc recommends an API key from the Claude Console, or workload identity federation, for a secret
shared across repositories, because an OAuth token is tied to the subscription of the person who
minted it (<https://code.claude.com/docs/en/github-actions>, fetched 2026-09-24; recheck when that
page stops recommending an API key or workload identity federation for a shared secret). The operator
keeps the shared OAuth secret on purpose. The account that holds it is tracked in
melodic-software/claude-code-account-rotation#145.

ADR 0037 measured the lanes' coverage (14 of the last 40 merged pull requests had no successful
code-review run; 1 was reviewed on the commit that merged) and retired them. The cause of that gap
was trigger timing, not the lanes existing: both callers ran on `opened`, `ready_for_review` and
`reopened` only, and "Workflows will not run on `pull_request` activity if the pull request has a
merge conflict" (GitHub, events that trigger workflows, fetched 2026-09-24; recheck when that page
stops saying so). An agent branch opened
while main had moved lost its one trigger, and no later push re-triggered it.

The seat layer ADR 0037 put in place reaches only pull requests that pass through the
pull-request skill; ADR 0037 records that pull requests opened any other way receive no review.

## Decision

1. **Both lanes are restored** as they stood before #4210: the two callers, their evidence guards,
   the shared guard library, and the skip-actors reader and list. The security lane's path gate
   was restored too, then removed the same day (see the addendum).
2. **Every push is reviewed.** Both callers trigger on `opened`, `synchronize`,
   `ready_for_review` and `reopened`. Drafts are still skipped. The push that resolves a merge
   conflict is a `synchronize` event, so a pull request that conflicted when it opened is reviewed
   once it no longer does.
3. **Per-push runs do not stack.** Each caller has a workflow-level per-pull-request concurrency
   group with `cancel-in-progress: true`, so a newer push cancels the older run. The code-review
   lane keeps its repo-wide job queue, and sets `max-reviews-per-pr: 0` so a busy pull request is
   not silently capped.
4. **A failed review shows red.** Both callers set the ci-workflows `status-check` input
   (ci-workflows#619), which publishes `review / claude-review-status` and
   `security-review / claude-security-review-status`. Each goes red and names the failure class
   (`auth`, `rate-limit`, `overloaded`, `no-delivery`, `other`) when the review fails.
5. **No review check is required.** `ci-status` stays the only required check. The lanes, their
   evidence guards and the status checks must never be added to required status checks;
   `ci-status` requires the lanes instead (2026-10-30 addendum).
6. **The seat layer stays as a second layer.** The `pr_skill_evidence` map, the ready step, and
   the three advisory readers from ADR 0037 keep running beside the lanes.

## Consequences

- Review spend rises from one run per pull request to one per push for both lanes, drawn on the
  subscription window the interactive sessions share. Cancelling superseded runs bounds it.
- `REVIEW.md` keys the security split on the security workflow file existing. With the file
  restored, the code-review lane again leaves security findings to the security lane, which is the
  split the `review` plugin's skills state.
- The skill-degrade guard on the code-review lane will meet #4306 (the skill returns no content
  inside the lane) on every push until that is fixed.
- ADR 0037's revisit trigger "the review-count or last-reviewed-head comment appears on a pull
  request opened after this change" no longer applies: those comments are expected again.
- The fleet's managed callers come from `melodic-software/standards` `components/claude-lanes/`;
  their trigger set is changed there, not here.

## Revisit triggers

- A status check shows the same failure class repeatedly → fix the cause (credential, usage
  window) rather than muting the check.
- Per-push spend exceeds what the operator accepts → reintroduce `max-reviews-per-pr` or drop
  `synchronize` on one lane, and record which.
- The autonomy security-review policy's floors change so that a class below C3 must not run the
  security lane → reintroduce `paths-file`, and record why.
- Rounds-to-pass (the address-feedback rounds a pull request takes before its review threads
  clear), once measured, shows pull requests regularly reaching the round cap
  (`loop.review-rounds: 3` in `docs/conventions/pr-pipeline.yaml`) → check whether per-push
  review finds new defects or re-reports old ones, narrow the per-push scope, and record which
  ([2026-10-25 decision record](https://github.com/melodic-software/claude-code-plugins/issues/7642#issuecomment-6402548080)).

## Addendum (2026-09-24): the security lane runs on every pull request

The operator decided that the security lane reviews every non-draft pull request, not only those
touching a path in `.github/claude-security-paths`. The caller now passes neither `paths` nor
`paths-file`, which the reusable treats as "every call is relevant". The lane stays advisory and is
never a required check.

The operator's rule is a code review and a security review on every pull request. The autonomy
plugin's security-review policy
([`plugins/autonomy/reference/guardrails/security-review.md`](../../plugins/autonomy/reference/guardrails/security-review.md))
sets per-class floors (C2 not required, C3 advisory, C4 and C5 blocking) and lets a binding
tighten any cell, never weaken one. An advisory security review on every pull request, C2
included, is a permitted tightening.

That tightening is advisory today. It lives in this ADR and in the callers, and neither is a
binding surface: the policy's knobs bind only on the org's security governance surface, the
settings-as-code home `melodic-software/github-iac`, and the security-binding schema resolves no
axis from a repo-local surface. The binding cell is
`verification_blocking.ai-review.C2: advisory`. No security binding exists in github-iac yet. An absent binding is fail-closed, not a
defaulted policy: it blocks autonomous dispatch, every signal goes to the human gate, and no
security axis resolves from a documented default. The tightening becomes binding only once that
document is authored. The
trigger to author it is running the autonomy plugin's guided setup (`/autonomy:setup`) for the
org. Trigger frequency and path scope have no dimension in the binding and stay in this ADR and
the callers.

`.github/claude-security-paths` stays: the `security` class of the `pr_skill_evidence` map in
`.claude/source-control.md` reads it for the seat-run security review, and the `ci.yml` evidence
reporter checks it out from the base to serve that map. With no path list, the reusable's
incremental relevance skip (ci-workflows#259) no longer applies, so every push to a ready pull
request is security-reviewed.

## Addendum (2026-09-24): the lanes carry only the callers and the status check

The operator approved removing the repo-owned bookkeeping this record had restored beside the
lanes. Each lane is now its caller job plus the reusable's `status-check` output, and nothing
else in this repository.

- Decision 1 is narrowed: the evidence guards (`review-skill-evidence`,
  `security-review-evidence`), their shared library, the skip-actors reader and
  `.github/claude-skip-actors` are deleted. The security caller states the skip-actors list
  inline until the later re-pin drops the input (ADR 0002, 2026-09-24 addendum).
- Decision 4's `status-check` is the only signal that a review failed.
- Decision 5 still holds: no review check is required, and `ci-status` stays the only required
  check.
- Decision 6 is withdrawn: the seat layer's evidence system is removed (ADR 0037, 2026-09-24
  addendum). The ready step stays, without the evidence.
- The first addendum's reason for keeping `.github/claude-security-paths` no longer holds. Nothing
  reads the file, so it is deleted.
- The Consequences bullet about the skill-degrade guard meeting #4306 no longer applies: that guard
  is deleted.
- The re-pin to ci-workflows v0.29.0 (ci-workflows#622) completes this: both callers pass only
  `runner`. The reusable now skips bot actors and fork pull requests itself, always publishes the
  status check, and has no `workflow_dispatch` re-review, no per-PR cap and no path gate, so
  `skip-actors`, `status-check`, `max-reviews-per-pr`, `timeout-minutes` and `pr-number` are
  gone from the callers. A new review comes from a push, a reopen, or a draft-then-ready flip.

## Addendum (2026-10-02): a push reviews what changed, one job per lane

The operator approved trimming both lanes on 2026-10-02: "Yeah, anything here that would improve
quality, efficiency, and accuracy, and optimize performance, I approve." and "Whatever you have to
do, I approve it." This narrows decisions 2 and 4. The narrowing is in effect on this repository
since the 2026-10-03 standards sync (#6024) re-pinned both hosted callers to ci-workflows v0.32.0.

The reason is the concurrency limit. GitHub runs at most 60 Linux jobs at once for the org, and
the operator will not pay to raise it. Two peak windows on this repository were measured as each
lane's share of the Linux runner-seconds of every job in flight, reconstructed from the Actions
jobs API:

| Peak window (UTC) | Code review | Security review | Both lanes |
|---|---|---|---|
| 2026-09-28 19:15-19:30 | 19.4% | 5.0% | 24.4% |
| 2026-09-30 05:15-05:30 | 8.0% | 6.6% | 14.6% |

Review volume, counted over the three full UTC days 2026-09-29 00:00 to 2026-10-02 00:00: every
run of each lane's workflows (`claude-review.yml` and `claude-review-hosted.yml`;
`claude-security-review.yml` and `claude-security-review-hosted.yml`) whose conclusion was
`success` or `failure`, read through the Actions runs API one hour at a time so that no query
reached the API's 1,000-result cap, every page read. A draft's run is `skipped` and is not
counted.

| Lane | Runs | Per day | Pull-request branches | Runs per branch |
|---|---|---|---|---|
| Code review | 1,271 | 423.7 | 416 | 3.06 |
| Security review | 1,464 | 488.0 | 419 | 3.49 |

Every push to a ready pull request started 4 jobs, a review job and a status job per lane.

1. **Decision 2 is narrowed.** Drafts are still skipped. `opened`, `reopened` and
   `ready_for_review` review the whole pull request. A later push reviews only the pull request's
   files that changed since the lane's last completed review. Each lane records that review's head
   in one pull request comment it writes as `github-actions[bot]` and edits after each completed
   review. A push reviews the whole pull request again when no earlier review is recorded, the
   recorded head is not an ancestor of the new head (force push or rebase), 300 or more files
   changed since, a base-branch merge since then changed a file the pull request also changes
   (or 300 or more files, too many to check), or the API returns no patch for a changed text file
   (too large to show). A push that changes none of the pull request's files gets no new review.
2. **Documentation-only scopes skip the security lane.** When every file in scope matches
   `docs/**/*.md`, `**/README.md` or `**/CHANGELOG.md`, no security review runs and its check is
   green. Skill, agent, command, rule, `CLAUDE.md` and `AGENTS.md` files are agent instructions,
   not documentation, and are always security-reviewed; the reusable enforces this whatever a
   caller's `docs-only-paths` lists. This is the one exception to the
   operator's rule of a security review on every pull request.
3. **Decision 4 is narrowed.** Each lane is one job, which goes red, naming the cause, when no
   review happened; a review that was not needed is green. The code-review check keeps its name,
   `review / claude-review-status`. The security-review check is `security-review /
   security-review`, the context the `security-review-gate` org ruleset named until
   melodic-software/github-iac#614 retired it on 2026-10-04; `security-review /
   claude-security-review-status` and `review / review` no longer report. The babysit merge gate
   accepts either security check name (melodic-software/claude-code-plugins#5995). Decision 5 still
   holds: only `ci-status` is required.
4. **Timeouts fit measured durations.** Outside its Claude step, a review job took p95 17 s and
   max 82 s (1,169 code-review and 1,366 security-review successful jobs in the window above). The
   code-review step keeps its 11-minute limit and its job stops at 13 minutes (was 15); the
   security-review step stops at 14 minutes (was 18) and its job at 16 (was 25).

The change lives in the ci-workflows reusables (melodic-software/ci-workflows#653) and the
standards caller components (melodic-software/standards#662). This repository's callers are
sync-managed and pick it up with the sync that carries the re-pin.

Revisit when a defect lands that an incremental review missed and a whole review of the same pull
request would have flagged: set `incremental-review: false` on both caller components in
melodic-software/standards (its runner-policy contracts for these reusables allow that input),
let the sync carry it here, and record why.

## Addendum (2026-10-30): the lanes gate merges through ci-status

The owner's [2026-10-24 direction](https://github.com/melodic-software/claude-code-plugins/pull/9595#issuecomment-6380383362) makes the review lanes the gate that decides whether a pull request is mergeable
or needs a person, and the [2026-10-25 decision record](https://github.com/melodic-software/claude-code-plugins/issues/7642#issuecomment-6402548080) amends this record to match. No ruleset requires a review check,
but `ci-status` fails a non-draft pull request unless both lanes reviewed its head, and fails while
a lane's hold label stands until a trusted person lifts it, with the exceptions the last step's comment listed at [22a3301e3c](https://github.com/melodic-software/claude-code-plugins/blob/22a3301e3c2852228fc17b9b147f0cd1f72bf7ee/.github/workflows/pr-require-checks.yml#L6038-L6066) (`.github/workflows/pr-require-checks.yml`,
the `Require both review lanes on this head`, `Fail a pull request carrying the human-gated label`
and `Fail a review-lane hold an untrusted account lifted` steps). [ADR 0002's 2026-10-30
addendum](0002-default-on-ai-review-advisory-with-earned-promotion.md#addendum-2026-10-30-the-review-lanes-gate-merges-through-ci-status)
states the exemptions. The Context's "does not mean a review blocks a merge" and Decision 5's
advisory wording are amended to match; Decision 5's rule that no lane check is added to the
required status checks stands.
