# Seat the mandatory reviews on the operator's session and retire the OAuth lanes

- Status: accepted
- Date: 2026-09-19
- Superseded in part by [ADR 0148](0148-adopt-composable-ci-workflows-factory-architecture.md)
  (formerly ADR 0038, 2026-09-24): decision 2 (both OAuth lanes retire) and the
  consequences and revisit triggers that follow from it. Both lanes continue running on every
  push until Wave 2.3 retires legacy review workflows; the seat layer in the other decisions stands as a second layer.
- Amended by [ADR 0062](0062-allow-api-keys-from-the-operator-s-own-linked-console-orgs.md)
  (2026-10-11): the Context's premise that the operator cannot use API keys no longer holds.
- Superseded in part by the 2026-09-24 removal addendum below: the evidence system of decisions
  1, 3, 4, 5, 6 and 8 is removed. Decision 7 and the ready step's merge-then-flip shape stand.
- Superseded in part by
  ADR 0096 (retired; its rule is in the
  [branch-update criteria](../../plugins/source-control/reference/branch-update-criteria.md))
  (2026-11-08): decision 4 and the "What stands" entry on merging, never rebasing.
- Supersedes, for this repository: the lane wiring, the skip-actor exception, and the once-per-PR
  trigger set recorded in ADR 0002. ADR 0002's posture of advisory before blocking and earned
  promotion, which this record applied, is superseded by ADR 0002's 2026-10-30 addendum: the
  review lanes gate merges through `ci-status` ([2026-10-24 direction](https://github.com/melodic-software/claude-code-plugins/pull/9595#issuecomment-6380383362)).
- Narrowed by Q500 and Q501 ([2026-10-26 decision record](https://github.com/melodic-software/claude-code-plugins/issues/7642#issuecomment-6420924529)). Q500: "with a CI lane no local review in prep or at
  ready, CI reviews the whole PR once on ready then only each push's changes; blocking-only
  after the first review; fix rounds capped at 3". Q501: "ready = complete and through local
  gates, starts automations; `pr_open_state` default `ready`; the AGENTS.md draft section is replaced by the rule in
  `/source-control:pull-request`". Prep's review and the ready
  step's reviews run only for a lane the CI review lanes do not cover healthily
  (`/source-control:pull-request`, review venue); this repository sets `pr_open_state: ready`
  (`docs/conventions/source-control.yaml`); `loop.review-rounds` is 3
  (`docs/conventions/pr-pipeline.yaml`). "Blocking-only after the first review" is implemented
  ([#13163](https://github.com/melodic-software/claude-code-plugins/pull/13163)) and set by
  `loop.findings-after-first-review` (default `blocking-only`, `docs/conventions/pr-pipeline.yaml`).
- Superseded in part by `docs/conventions/source-control.yaml` (`pre_ready` step `verify`,
  `enabled: false`): the "What stands" entry's verify gate on the merged head no longer runs at
  ready in this repository.

## Context

Two GitHub Actions lanes ran the Claude code review and security review on every pull request
through a subscription OAuth token (`CLAUDE_CODE_OAUTH_TOKEN`). Both triggered once per pull
request, on open, ready-for-review, and reopen, and GitHub skips a `pull_request` run while the
pull request conflicts with its base. Agent branches here are routinely opened or flipped while
main has moved, so the one trigger that would have reviewed them was swallowed, and a later push
never re-triggered a review.

Measured over the last 40 merged pull requests (read over REST on 2026-09-12): 14 received no
successful code-review run on any commit, and 1 was reviewed on the commit that merged. The lanes
were the largest single line of the Actions spend, they posted a review-count comment on every
pull request, and the operator cannot use API keys, so every review in CI drew on the same
subscription window the interactive sessions use.

The repository already had the pieces of a different posture: a fixed pre-PR order
(`docs/contracts/pre-pr-ordering/README.md`) whose steps are implemented by installed skills,
a hook-written ledger of every Skill tool call (harness-ops `skill-usage.jsonl`), a pull-request
skill that owns creation and merge, a required `ci-status` check that already carries the body
contract as advisory steps, and a babysit merge gate that reads pull-request state over REST.

## Decision

**The mandatory reviews run on the operator's seat, and the pull request carries the evidence.**

1. **The mandatory set is the pre-PR order's implementing skills, routed by changed-file class.**
   The map is the `pr_skill_evidence` key of `.claude/source-control.md`: code owes
   `verification:confirm` (the terminal skill), one fresh-context review (`review:quality-gate`
   under 50 changed lines, `review:fanout` above), and `simplify`; markdown owes `ai-slop:audit` and
   `docs-hygiene:audit-noise`; renames owe `docs-hygiene:rename-references`; skills and agents
   owe `skill-quality:check`; rules owe `instruction-placement:check`; the security surfaces listed
   in `.github/claude-security-paths` owe `review:security-review`, run locally over the draft's
   diff at the retired lane's breadth. A map absent from every layer is inert, so the mechanism
   presumes nothing about another repository.
2. **Both OAuth lanes retire**, with their evidence guards, the shared guard library, the
   skip-actors reader and list, and the review-count and last-reviewed-head comments. No review
   surface in GitHub Actions depends on the subscription token, and none bills usage credits.
3. **Evidence is a ledger row plus a body block.** Every skill-usage row now carries the commit
   the skill was invoked at and the pull request number when the branch records one. The
   pull-request skill renders a fenced `skill-evidence` block under the body's Verification
   section, one `<skill> <sha> <utc-timestamp>` row per skill. That is one grammar with two
   readers: the script `plugins/source-control/scripts/skill-evidence.sh` (the renderer, and the
   reader behind the hook and the validator) and the babysit gate's Python parser, pinned to the
   same row format and the same freshness rule.
4. **Freshness has two tiers.** A row is stamped when a skill is invoked, before any edit the
   skill goes on to make, so the terminal skill's row must equal HEAD exactly and every other
   skill's row must sit on HEAD's history. A base refresh by merge keeps every non-terminal row
   and re-runs the terminal skill; a rebase or amend rewrites the SHAs and invalidates every row,
   so once a pull request exists the ready step merges and never rebases.
5. **The ready flip is the evidence-bearing run.** `/source-control:pull-request ready` refuses
   without a pull request, merges the base, runs whatever the head still owes in the convention's
   order with the terminal skill last, renders the block, and flips. Every pull request opens as
   a draft.
6. **Three advisory readers, none of them a gate.** A PreToolUse hook on the ready flip
   (`gh pr ready`, the GraphQL mutation through `gh api`, the GitHub MCP update with
   `draft:false`) injects a notice naming the missing skills and never blocks. A step inside
   `ci-status`, after the aggregate and as a fall-through step, reads the block over REST and
   upserts one comment carrying one marker line per evaluated head, adding the
   `needs-skill-evidence` label where github-iac has provisioned it; it never turns the required
   check red. The babysit merge gate reports a `skillEvidence` record for every tier and routes a
   gap to a worker that runs the ready step; no tier holds a merge on it.
7. **One deterministic detector enters CI now.** The ai-slop detector reports on changed
   markdown as lint-job warnings. Audit-noise waits for a zero baseline, instruction-placement
   waits for a verdict, and skill-quality already ran there.
8. **Promotion is earned on a measured window.** After 40 merged pull requests or 30 days,
   whichever comes second, `skill-evidence.sh report` reads the validator's markers over REST and
   returns, per gate, how often it fired and how often a later head carried a clean block. Each
   advisory reader is then promoted or deleted on that data, per ADR 0003.

## Evidence

- Coverage baseline: 40 merged pull requests read over REST on 2026-09-12, 14 with no successful
  review-lane run, 1 reviewed on the merged head. Pull request #4210 carried the plan for this
  change.
- GitHub skips `pull_request` runs while the pull request has a merge conflict (the events
  reference, fetched 2026-09-12; recheck when that page stops saying a merge conflict skips
  `pull_request` runs).
- Two fresh-context reviews of the plan found that a rule demanding every row at HEAD marks every
  mutating skill stale by construction, because rows are stamped at invocation; the two-tier rule
  above is the repair, pinned by the script's suite.
- `git check-ignore --no-index` still consults the repository's own ignore rules, so the class
  matcher keeps only matches whose source is its own patterns file (probe, 2026-09-13).

## Consequences

- The evidence is self-reported. A plain file write can forge a ledger row or a body block; the
  guardrails write-bypass hook fences shell redirect forms only. This is the same-name
  forgeability ADR 0024 already accepts for every GitHub-account action here, and it holds while
  the readers are advisory. If autonomous merge is enabled, the evidence must move to an
  App-authored check.
- Pull requests opened outside the pull-request skill (the GitHub UI, a bare REST call, a bot)
  receive no review at all and only the advisory comment. The retired lanes reviewed those
  operator-account pull requests when their one trigger fired; that coverage is gone.
- Every base refresh re-runs the terminal skill on the seat. That is the cost of refreshing, and
  it replaces the lanes' cost of one review per pull request at most.
- On merge, every open non-draft pull request carries no block yet, and the babysit worker tier
  is on in this repository, so each one is routed once per head to a worker that runs the ready
  step. The backfill therefore costs one mandatory-set run per open pull request.
- The security class fires on nearly every non-docs pull request, at the breadth
  `.github/claude-security-paths` declares. Narrowing the list narrows the class.
- The validator's map, script and engine come from the base branch, so a pull request that changes
  them is judged by the previous versions until it merges, and that includes the pull request that
  introduces the validator, which the step declines with a notice because the base carries no
  engine.
- The measurement keys on the pull request's head SHA at merge time, read over REST, because the
  base ruleset squash-merges and the squash commit never appears in a row.
- The `needs-skill-evidence` label is IaC-owned and provisioned through github-iac; until then
  the validator comments only. The org pull-request template (`melodic-software/.github`)
  should name the block; this repository deleted its local template to inherit the org default,
  so that wording is a request against the org repository.
- `REVIEW.md` and `.claude/rules/pr-body-contract.md` are sync-managed: byte-exact copies of
  their `melodic-software/standards` sources, guarded by `managed-files-guard`, so neither can
  change here. `REVIEW.md` still describes the security split by the presence of the retired
  workflow, which resolves to "the code-review lane reports security findings too" on this
  repository, and the body-contract rule does not yet name the `skill-evidence` block. Both
  wordings are requests against the standards repository, landed here by the next sync.
- The harness-ops writer and the source-control readers resolve the ledger path by paired
  defaults (`skill_usage_scope` and `skill_evidence_store`); harness-ops' `data-dir` scope is
  unsupported for evidence.

## Revisit triggers

- The promotion window closes → run `skill-evidence.sh report --repo` and promote or delete each
  advisory reader on its fired and agreed counts.
- Autonomous merge is enabled in effect → move the evidence to an App-authored check before any
  reader may hold a merge.
- A sampled pull request shows a creation path with no ledger rows → the pull-request skill is
  not the entry point agents use; widen the readers or route that path through it.
- The review-count or last-reviewed-head comment appears on a pull request opened after this
  change → an upstream caller still runs; find and retire it.
- The audit-noise corpus reaches zero findings on main → add its detector to the lint job's
  warning step.
- A forged row or block is observed → the readers stop being advisory on trust alone; revisit the
  App-authored check.

## Addendum (2026-09-24): the skill-evidence system is removed

The operator approved removing the evidence system this record introduced. With both lanes
restored on every push (ADR 0038), the review signal is the lanes' own status checks, and the
seat-side bookkeeping is no longer kept.

Removed:

- The `pr_skill_evidence` map in `.claude/source-control.md` and its grammar in the
  source-control config reference (decision 1's map).
- `plugins/source-control/scripts/skill-evidence.sh`, the `skill-evidence` body block, and the
  babysit gate's parser and `skillEvidence` record (decisions 3, 4 and 6).
- The `sha` and `pr` fields of harness-ops skill-usage rows, and the `branch.<name>.pr-number`
  git config key the create step wrote for them: no other reader used either.
- The `pr-ready-evidence-*` hooks and their `pr_ready_evidence_gate_enabled` and
  `skill_evidence_store` options (decision 6).
- The `ci-status` reporter step and the `needs-skill-evidence` comment and label (decision 6).
- The promotion window of decision 8, which had nothing left to measure.
- `.github/claude-security-paths`, whose only readers were the map's `security` class and the
  reporter.

What stands:

- Decision 7, the ai-slop warnings on changed markdown in the lint job.
- Every pull request opens as a draft, and `/source-control:pull-request ready` still merges the
  base (never a rebase), runs the security review over the pull request's diff and the verify
  gate on the merged head, and then flips. Prep's per-class routing (decision 1's skill set) is a
  table in the pull-request skill's prep reference instead of a config key.

The Consequences and Revisit triggers above that concern the ledger, the block, the readers or the
promotion window no longer apply.
