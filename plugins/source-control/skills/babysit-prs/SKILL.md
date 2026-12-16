---
description: "Babysit open GitHub pull requests as a repo fleet loop: safe default checks own PRs, fixes branch issues (no thread resolve/merge); 'worker' resolves outdated bot threads, gate-proven merges; 'autopilot' adds all authors under watched owners. Use to babysit/watch/advance a PR fleet or pair with /loop. Not for one PR: /source-control:pull-request."
user-invocable: true
disable-model-invocation: false
argument-hint: "[worker|autopilot|help] [--unattended] [owner/repo|#n|owner/repo#n]"
shell: bash
metadata:
  workflow-stage: operator
  summary: Tiered fleet pass advancing your open PRs
  cadence: continuous
---

# Babysit PRs

**Arguments.** `[worker|autopilot|help] [--unattended] [owner/repo|#n|owner/repo#n]`. Default: configured `default_tier` (`safe`) over own PRs; `worker` = fix + resolve pre-push-outdated bot threads + gate-proven merge; `autopilot` = all authors under watched owners; `help` = list flows + effective config.

## Pre-computed context

<!-- portability-ok: harness-executed pre-computed context; changing the command changes what the skill loads -->
Current login: !`gh api user --jq .login 2>/dev/null || echo "unknown"`
<!-- portability-ok: harness-executed pre-computed context; changing the command changes what the skill loads -->
Own open PRs here: !`gh pr list --state open --author "@me" --limit 200 --json number --jq 'length' 2>/dev/null || echo "unknown"`

Branch and working tree: run two separate Bash calls (`git branch --show-current`, then `git status --porcelain`), treating failure as unknown; keep them out of `## Pre-computed context` ([gather-block convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/gather-block/README.md#the-pre-compute-block-runs-as-one-shell-invocation)).

## Purpose

Advance open PRs under tiered autonomy where deterministic gate scripts enforce safety and the agent owns judgment. Safe default inspects your own PRs, fixes branch-owned issues, and reports; **safe never resolves threads and never merges**. Designed for `/loop /source-control:babysit-prs`.

Read [`${CLAUDE_PLUGIN_ROOT}/reference/review-discipline.md`](../../reference/review-discipline.md) before processing review findings (shared D1–D7 verification seam). GitHub forge commands live in [the GitHub provider reference](../../reference/providers/github/README.md).

## Modes and arguments

Parse `[mode] [--unattended] [scope]` orthogonally: `--unattended`, anywhere in the string, is neither a mode nor a scope; strip it first before parsing mode/scope. It governs only the `/autofix-pr` offer under "Boundary", never selects or raises a tier, and passes it to no script or skill. The bare word `unattended` and `--unattended=<value>` are not this modifier: stop and name `--unattended`.

| Mode | Behavior |
| --- | --- |
| *(none)* (`default_tier`, default `safe`) | Own PRs under watched/current owner; fix branch issues, report blockers/cadence. Never resolves threads or merges. |
| `worker` | Safe + auto-resolves *pre-push-outdated* bot threads (on own PRs, only those a lane login already answered; never CRITICAL/security or human threads) + gate-proven merges; requires Python |
| `autopilot` | All authors under watched owners; fix + resolve addressed threads (bot/AI/human) + gate-proven merges + ready-flip completed drafts; requires Python; deliberate solo-owner opt-in |
| `help` / `?` | Print common flows + effective configuration and stop |

**Explicit tier selection:** typed keyword wins; explicitly typed bare `/source-control:babysit-prs` (including in `/loop`) runs `default_tier`; auto-routed conversational triggers always run `safe`. Direct user orders ("merge `owner/repo#87` now") run the same guarded gates.

```text
/source-control:babysit-prs                     one pass at configured default_tier
/source-control:babysit-prs #87 | owner/repo | owner/repo#87
/source-control:babysit-prs worker | autopilot | help [--unattended]
/loop 15m /source-control:babysit-prs worker --unattended
```

## Scope resolution

Resolve deterministically, most specific first (read-only `gh`/`git`):

1. Explicit `owner/repo#N` or `owner/repo`.
2. Bare `#N` inside a git repo → current repo's `owner/repo#N`.
3. Bare invocation on a branch with an open PR authored by a self login → that PR only.
4. Bare invocation inside a repo under a watched owner (inferred as current repo's owner if unset) → that repo's own open PRs.
5. Otherwise (neutral cwd or unattended loop) → own open PRs across all watched owners.
6. Explicit conversation scope overrides cwd inference.

Own-authorship is the default safety boundary (widened only by explicit user order or `autopilot`); `watched_owners` is an always-on trust boundary even in `autopilot`.

## Autonomy tiers (per action class)

| Action class | Safe (default) | Worker | Autopilot |
| --- | --- | --- | --- |
| Discover, snapshot, report | yes | yes | yes (**all authors**) |
| Fix clear branch-owned CI/bot-review issues, commit, push | yes | yes | yes (research before giving up) |
| Dispatch a dedicated conflict worker (`git merge`, never rebase; worker never pushes, the orchestrator re-verifies and pushes; [reference/orchestration.md](reference/orchestration.md)) | no, report (inline mechanical freshness merges per [reference/loop.md](reference/loop.md)) | mechanical/textual only, escalate ambiguity | mechanical/textual only, escalate ambiguity |
| Resolve review threads | no, report | **pre-push-outdated bot threads only** | any **addressed** thread (bot/AI/human) |
| Merge PR | no, report readiness | gate-proven 100% ready only | gate-proven 100% ready only |
| Mark completed draft ready (`/source-control:pull-request ready --unattended`) | no, report | no, report | yes (after worker completeness check) |
| Refresh stale branch / post review trigger | orchestrator-only | orchestrator-only | orchestrator-only |
| `CHANGES_REQUESTED`, security/P1 | escalate | escalate | escalate |
| Posture, design, dependency acceptance | escalate | escalate | research first; escalate if uncertain |

- **Blast radius before fix/verdict/merge (every tier):** for shared artifacts (reusable workflow/action, shared config, published package), list and verify consumers first and state `Basis: verified` (`file:line`/tool output/URL); never `judgment`. Unsettled verdicts withhold as `UNCERTAIN` and escalate ([review-discipline](../../reference/review-discipline.md) §3; [`recommendation-basis.md`](../../context/recommendation-basis.md)).
- **Merge-conflict blocker string:** `"merge conflict; dedicated conflict-resolution agent required"` is mode-agnostic; safe tier still reports without dispatching a conflict worker.
- **Cross-tier invariants (all tiers):** never force-push (merge-only refspec fast-forward), never `--admin`, never delete dirty/unmerged branch or worktree, never change forge settings/secrets/protection/billing, never act outside `watched_owners`, never resolve unaddressed threads, never bypass the deterministic merge gate. Cap advisory-only fix rounds ([reference/orchestration.md](reference/orchestration.md)); never cap blocking defects.
- **Dependency hold-merge:** never autonomously merge Dependabot/Renovate PRs in any tier (merge gate refuses without `--allow-dependency`, used only on explicit user merge order).
- **Do-not-merge hold:** `do-not-merge` blocks unconditionally in every tier; `--unattended` and the autopilot merge tier also block on the resolved human-gated label (`needs-human` by default); `--block-labels` adds labels in the autopilot merge tier. No PR body or comment wording is ever a hold (blocking-defect member review feedback and a maintainer's "do not merge" revoking a decision-default are comment readers, neither a hold).

**Draft policy (per tier).** Drafts always enter scope. Safe reports only; worker and autopilot route zero-blocker drafts to a worker; only autopilot flips completed drafts with `/source-control:pull-request ready --unattended` rather than a bare draft flip. Unchecked human-only body items or `Draft:` lines hold drafts across all tiers.

## Autopilot

A set-aside power-user tier (solo-owner opt-in, never default; unsuitable with active human reviewers). Full rules, exclusions, draft handling, and widened scopes: [reference/autopilot.md](reference/autopilot.md).

## Autopilot merge tier

This config-gated escalation is off by default and active only while the operator sets `babysit_autopilot_merge_tier`. When enabled, it runs a genuine review pass under a second bot account (author ≠ approver), approving only when clean, then invokes the pinned merge gate with `--autopilot-merge-tier` layered onto `--merge --expected-head <sha>` (fail-closed; never routes around the gate; all criteria in [reference/safety.md](reference/safety.md)). The gate's `--unattended` path activates only when target `pr-pipeline.yaml` sets `merge.authority: local-babysit` and `merge.agent-identity` (enqueues LOW eligible PRs at pinned head once rung cells are promoted; comments MED/HIGH reasons; dequeues on stop/hold; [reference/safety.md#unattended-merge-path](reference/safety.md#unattended-merge-path)).

## Guarded mutations: deterministic gates, agent judgment

Invoke mutation gates **only** via their bundled `scripts/` wrappers (never bare command names or raw Python); both fail closed without `--allowed-owners`. **Read [reference/safety.md](reference/safety.md) ("Guarded Mutation Wrappers") before composing either command**; never reconstruct flags from memory.

- **Merge readiness** (`${CLAUDE_PLUGIN_ROOT}/scripts/source-control-babysit-merge`): safe runs read-only; worker/autopilot pass `--merge --expected-head <vetted-head-sha>` (preceded by `gh pr checks <N> -R owner/repo --required &&` for immediate merge, not arm/enqueue). If the expected-head pin is missing or no longer matches the live head, refuse and re-snapshot and reassess the new head instead of using `--allow-unpinned-head` (and never pass override flags unattended). This gate's `ready` field is the sole authority for calling a PR merge-ready, never the finding-classification gate's `READINESS_OK` (see [reference/safety.md](reference/safety.md) "Two Gates, One Merge-Ready Authority").
- **Once ready, stop:** after proving readiness (safe) or human-deferred merge, report and end the PR's cycle without arming a background monitor ([reference/orchestration.md](reference/orchestration.md)).
- **Thread resolution (`source-control-babysit-resolve-thread`):** safe lists only; worker resolves `--autonomous` limited to pre-push-outdated bot threads; autopilot widens to addressed threads including human. Always parse per-thread JSON `action` fields (exit 0 alone never proves resolution).
- **Independent resolution (`--independent-resolver`):** fresh-context non-author/non-merger resolver for addressed threads that never become `isOutdated` (e.g. docs PRs). One pinned thread per call, machine-validated evidence; refuses multi-finding threads (`skipped-multi-finding-thread`) and escalates; bot-only + security/P1 rules hold ([reference/independent-resolution.md](reference/independent-resolution.md)).
- **Agent judgment:** agent classifies severity and addressed status; **always escalate security/P1 threads with no exception** (even under `--resolve --thread-id` or `--include-human`, where the wrapper applies no severity screen).

## Fan out: one fresh worker per PR that needs one, per cycle

Engine-backed cycles acquire the queue lease, run orchestrator-only transitions (stale-branch refresh, review triggers, global cleanup), and spawn one fresh worker per actionable PR (`needs_worker`) up to `babysit_worker_concurrency_cap` (untrusted PR fields fenced as data; [reference/orchestration.md](reference/orchestration.md)). Unchanged PRs get no worker. Each worker acquires its PR lease + isolated worktree ([reference/worktrees.md](reference/worktrees.md)), freshens/fixes/pushes, cleans up on merge, and releases lease (conflict workers never push).

A non-draft PR with zero blockers and no untriaged material feedback goes directly to the merge gate: in default (safe) mode, run without `--merge` and report readiness without merging; pass `--merge --expected-head <snapshotted-head-sha>` only in `worker` or `autopilot` mode or on an explicit user order to merge that PR, pinned to the exact head SHA from the snapshot (a missing or stale pin must refuse the merge, never an unattended unpinned override). When active, an enabled autopilot merge tier adds the tier flags from [reference/safety.md](reference/safety.md), never the flagless base command.

**Zero-blocker drafts are the exception:** always route them through a worker and never directly to the merge gate. In autopilot, that worker assesses readiness: a completed draft is marked ready with `/source-control:pull-request ready --unattended`, while a genuinely in-progress draft stays draft and is reported and escalated with the reason.

## Effective configuration (substituted at load)

Configuration selects targets and thresholds; it never widens tier authority or turns an auto-routed invocation into standing merge authority. Unexpanded `${user_config.…}` tokens mean unset. Fill `<angle-bracket>` slots in reference files from this table; pass values to scripts as explicit CLI flags only ([Reference a saved value](https://code.claude.com/docs/en/plugins/manifest-reference#reference-a-saved-value)).

| Key | Value | Flag delivery | Unset behavior |
| --- | --- | --- | --- |
| `babysit_watched_owners` | `${user_config.babysit_watched_owners}` | `--owners`, `--allowed-owners` (fail-closed) | current repo's owner |
| `babysit_self_logins` | `${user_config.babysit_self_logins}` | `--extra-self`, `--self-logins` | none (+ current login) |
| `babysit_intended_write_identity` | `${user_config.babysit_intended_write_identity}` | `--intended-write-identity` | dormant |
| `babysit_default_tier` | `${user_config.babysit_default_tier}` | prose only | `safe` |
| `babysit_merge_method` | `${user_config.babysit_merge_method}` | deprecated `--method` | `auto` (repo, then squash) |
| `babysit_stacked_prs` | `${user_config.babysit_stacked_prs}` | `--stacked-prs` when `true` | `false` (hold stack layer) |
| `babysit_autopilot_merge_tier` | `${user_config.babysit_autopilot_merge_tier}` | prose only | `false` |
| `babysit_lane_logins` | `${user_config.babysit_lane_logins}` | `--lane-logins`, `--own-pr-lane-logins` | fail-closed / repo `merge.agent-identity` |
| `babysit_approver_bot_logins` | `${user_config.babysit_approver_bot_logins}` | `--approver-bot-logins` | fail-closed when enabled |
| `babysit_merge_block_labels` | `${user_config.babysit_merge_block_labels}` | deprecated `--block-labels` | fail-closed if repo declares none |
| `babysit_review_trigger_phrase` | `${user_config.babysit_review_trigger_phrase}` | `--trigger-phrase` | dormant |
| `babysit_review_bot_logins` | `${user_config.babysit_review_bot_logins}` | `--review-bot-logins` | trigger + settle dormant |
| `babysit_review_gate_context` | `${user_config.babysit_review_gate_context}` | deprecated `--review-gate-context` | absent |
| `babysit_review_settle_minutes` | `${user_config.babysit_review_settle_minutes}` | `--review-settle-minutes` (pair with bot logins) | dormant |
| `babysit_ci_gateway_context` | `${user_config.babysit_ci_gateway_context}` | deprecated `--ci-gateway-context` | unused |
| `babysit_extra_bot_logins` | `${user_config.babysit_extra_bot_logins}` | `--extra-bot-logins` | structural bot detection only |
| `babysit_extra_dependency_manager_logins` | `${user_config.babysit_extra_dependency_manager_logins}` | deprecated `--extra-dependency-manager-logins` | built-in dependabot/renovate only |
| `babysit_approval_downgrade_logins` | `${user_config.babysit_approval_downgrade_logins}` | deprecated `--approval-downgrade-logins` | structural downgrade on blocking-prose approvals |
| `babysit_skip_downgrade_logins` | `${user_config.babysit_skip_downgrade_logins}` | `--skip-downgrade-logins` | dormant |
| `babysit_max_quiet_recheck_seconds` | `${user_config.babysit_max_quiet_recheck_seconds}` | `--max-quiet-recheck-seconds` | `14400` |
| `babysit_stuck_check_age_seconds` | `${user_config.babysit_stuck_check_age_seconds}` | `--stuck-check-age-seconds` | `1800` |
| `babysit_advisory_fix_round_cap` | `${user_config.babysit_advisory_fix_round_cap}` | `--fix-round-cap` | `100` |
| `babysit_worker_concurrency_cap` | `${user_config.babysit_worker_concurrency_cap}` | prose only | `10` |
| `babysit_worktree_root` | `${user_config.babysit_worktree_root}` | `--root` | `${CLAUDE_PLUGIN_DATA}/worktrees` |
| state dir (fixed) | `${CLAUDE_PLUGIN_DATA}/state/babysit-prs` | `--state-dir` | n/a |

Repository-policy keys (`babysit_merge_method`, `babysit_merge_block_labels`, `babysit_review_gate_context`, `babysit_ci_gateway_context`, `babysit_extra_dependency_manager_logins`, `babysit_approval_downgrade_logins`, `babysit_skip_downgrade_logins`) resolve from default-branch `docs/conventions/source-control.yaml` per [config-resolution.md](../../reference/config-resolution.md#babysit-prs-repository-policy-keys) (unreadable file fails closed). Review-settle pair and trigger phrase are `userConfig`-only. Configure via `/plugin` or `/source-control:setup`.

## Engine and degrade

Engine and gates are stdlib Python under `${CLAUDE_PLUGIN_ROOT}/skills/babysit-prs/scripts/` (all ship `--help`). Without Python: `worker`/`autopilot` stop naming the prerequisite; safe degrades to [reference/loop.md](reference/loop.md) reporting merge-readiness as unchecked.

**Sandboxed sessions (cloud GitHub proxy GraphQL 403):** switch to REST rather than re-authenticating (provider reference "Sandboxed sessions"). Review-thread `isResolved` ([`PullRequestReviewThread`](https://docs.github.com/en/graphql/reference/pulls#object-pullrequestreviewthread)) has no REST equivalent: the merge gate reports `threadResolutionProven: false`, `unresolvedThreadCount: null`, and readiness `UNPROVEN` (never `0`/clean). `reviewDecision` similarly cannot prove approval over REST. Run merge passes where GraphQL is served.

## Per-PR checklist (safe core, each PR, every iteration)

Oldest-first FIFO ([reference/loop.md](reference/loop.md)):

- [ ] **Step 0, Discovery:** open in-scope PRs (0 PRs → report & schedule idle wake).
- [ ] **Step 0.1, Fresh rescan:** `${CLAUDE_PLUGIN_ROOT}/scripts/fetch-all-pr-comments.sh` (set `FETCH_COMMENTS_OWNER`/`FETCH_COMMENTS_REPO` if outside checkout); filter own replies; forge is source of truth.
- [ ] **Step 0.2, Checkout:** align HEAD with forge PR head (detached if branch locked in sibling worktree); read-only on mismatch/dirty tree.
- [ ] **Step 0.3, Freshness:** fetch + `git merge-base --is-ancestor`; merge-only (never rebase).
- [ ] **Step 1, Event delivery:** cloud poll / push channel / one Monitor watch per session.
- [ ] **Steps A–F, Iteration:** terminal check, CI classification, extract findings, per-finding D1–D7.5 ([review-discipline](../../reference/review-discipline.md) §3), run `${CLAUDE_PLUGIN_ROOT}/scripts/babysit-readiness-gate.sh <N>` (append `--extra-self "<val>"` if `${user_config.babysit_self_logins}` set; must exit `0` with `READINESS_OK` = findings decomposed, NOT merge-ready).
- [ ] **Step 5, Commit + push:** one refspec push per wave; replies cite commit SHAs.
- [ ] **Step 6–7, Transition & self-pace:** next-oldest PR; schedule next wake per §5.3.

Write the per-PR outcome report to `<working-notes>/babysit-report.md` (§5.5). Print Reporting lines + report only on material change; verify actions on forge rather than model memory; §5.4 never-do list overrides all else.

## Operational runbook (engine-backed cycle)

Follow [reference/runbook-cycle.md](reference/runbook-cycle.md) each cycle; read [reference/safety.md](reference/safety.md) before mutating and [reference/worktrees.md](reference/worktrees.md) + [reference/orchestration.md](reference/orchestration.md) before dispatching workers. Python-free safe runs use [reference/loop.md](reference/loop.md).

## Reporting

Report only material changes (waiting-on-user PRs first); stay silent when nothing materially changed:

```text
repo#number (@author) | checks | action | open items
```

Material findings: pushed fixes, new failing/pending required checks, new blocking bot feedback, new human comments (1 notification per comment ID, no auto-reply), merged/enqueued (`action: enqueue`, `mergeQueue.position`)/dequeued/merge-pending/auto-merge PRs, approval-held checks, permission-deferred pinned commands ([reference/safety.md](reference/safety.md)), escalations, or suspicious state changes (conflicts, moved head SHA, changed protection). Recommend next interval per [reference/loop.md](reference/loop.md) §5.3.

## Boundary, the built-in `/autofix-pr` command

Both watch a pull request and push fixes to it, so "watch my PR and fix what breaks" can land on
either.

- **`/autofix-pr` (built-in command)**: spawns a cloud session that watches the current branch's PR
  and pushes fixes when CI fails or reviewers comment, and keeps running after the local session
  ends. It is reserved for the person to run; the model does not invoke it.
- **This skill (marketplace plugin).** A fleet pass over the person's open PRs from the local
  session, under tiered autonomy, with deterministic gates on every mutation; the safe tier never
  resolves threads or merges.

**Native suggestions.** Resolve `native_suggestions` by walking these layers from highest to lowest and stopping at the first one that is set:

1. The personal `docs/conventions/source-control.local.yaml` value.
2. The team `docs/conventions/source-control.yaml` value.
3. `${user_config.native_suggestions}` (a literal unexpanded token means unset).
4. None set: `on`.

If the layer you stop at holds a value other than `on` or `off`, name it and resolve `on`; never fall through to a lower layer. When the result is `off`, skip the offer below and write nothing in its place, not even a note that it was skipped or why.

**Routing.** When the person wants one PR watched after this session ends, offer it to the person: If /autofix-pr is available in your session (gate basis: it registers hidden and gated and needs forge CLI and cloud-session access; records in [reference/native-autofix-pr.md](reference/native-autofix-pr.md)) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), you can run it instead of or alongside this skill for that PR.
Prefer this skill for the fleet, for tiered merge authority, and for anything the gates must prove. With `--unattended`, omit the offer, write `Withheld suggestion (unattended): /autofix-pr` in the output, and do not ask; without it, ask.

**Mutation gate.** Both push to the PR branch. When `/autofix-pr` runs on a PR this skill also
works, fetch before each fix commit and skip a finding the cloud session already fixed. This skill
never runs `/autofix-pr` on the person's behalf.

**Availability is never assumed.** The command registers hidden and gated, and needs forge CLI and
cloud-session access; this section states what to do when the person can run it, never that it is
present. The four-part records live in
[reference/native-autofix-pr.md](reference/native-autofix-pr.md).

## Spoke paths

Replace `<skill-dir>` with `${CLAUDE_SKILL_DIR}` and `<plugin-root>` with `${CLAUDE_PLUGIN_ROOT}` in `reference/` commands ([manifest reference](https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves)).

## Related

- Standing or drain loop over one repo: /source-control:babysit-loop.
- Single-PR lifecycle: /source-control:pull-request.
- Escalated PRs needing operator decisions: /work-items:attend-queue.

## Gotchas

- **Survey-without-classifying:** gate via `babysit-readiness-gate.sh`, never prose claims.
- **`READINESS_OK` ≠ merge-ready:** only `source-control-babysit-merge`'s `ready` field authorizes MERGE-READY.
- **Multi-finding comments:** N severity markers = N items; dispatch the extractor subagent when the findings would crowd the main context ([review-discipline](../../reference/review-discipline.md) §2).
- **Forge is state store:** re-query API rather than trusting memory; checkout PR head before D2; filter own prior replies (§1); parse JSON `action` fields rather than exit 0 alone.
- **Self-blocking required CI check:** cannot gate-merge; surface for one-time human admin-merge bootstrap.
- **Shared [API budget](../../reference/providers/github/README.md#api-budget):** one background watch per session (≥90 s), serial writes, stop on first rate-limit error.

## Reference index. Load on demand

| File | Load when |
| --- | --- |
| [reference/safety.md](reference/safety.md) | Before any mutation; guard map: [reference/guard-contract.md](reference/guard-contract.md) |
| [reference/runbook-cycle.md](reference/runbook-cycle.md) | Engine-backed queue/worker cycle sequence |
| [reference/loop.md](reference/loop.md) | Safe tier or Python-free degrade loop |
| [reference/orchestration.md](reference/orchestration.md) | Worker dispatch, concurrency cap, leases, conflict resolution |
| [reference/cadence.md](reference/cadence.md) | Next wake interval & `recommended_cadence` |
| [reference/freshness.md](reference/freshness.md) | `branch_freshness.state == "behind"` |
| [reference/stuck-checks.md](reference/stuck-checks.md) | Stuck/approval-held checks or short conflicting check list |
| [reference/review-trigger.md](reference/review-trigger.md) | External AI reviewer summoning/gate |
| [reference/autopilot.md](reference/autopilot.md) | Running `autopilot` tier |
| [reference/worktrees.md](reference/worktrees.md) | Per-PR worktree lifecycle |
| [reference/feedback.md](reference/feedback.md) | Review comment classification & bot taxonomy |
| [reference/native-autofix-pr.md](reference/native-autofix-pr.md) | `/autofix-pr` verification records |
| [reference/independent-resolution.md](reference/independent-resolution.md) | Resolving addressed non-outdated bot threads |
| [`${CLAUDE_PLUGIN_ROOT}/reference/review-discipline.md`](../../reference/review-discipline.md) | Full per-PR finding verification discipline |
