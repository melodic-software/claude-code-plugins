---
description: "On explicit opt-in, self/code/security modes also run bundled code-review or security-review if available. Single-lens review checkpoint (self, code, code-design, architecture, security, spec, close-out, downstream, pr, criteria, slice, restatement), delegated reviewer. Use when: 'review this', 'self-review', 'quality gate', written change matches spec/issue/plan, shipped container close-out review, what could break/blast radius, after implementation."
argument-hint: "[self|code|code-design|architecture|security|spec|close-out|downstream|pr…] [--unattended]"
user-invocable: true
disable-model-invocation: false
allowed-tools: ["Bash(git branch --show-current)", "Bash(git status --porcelain | head -20)", "Bash(git rev-parse:*)", "Bash(git merge-base:*)", "Bash(git diff:*)", "Bash(git log:*)", "Bash(git show:*)", "Bash(git ls-files --others --exclude-standard)", "Bash(git ls-remote --symref origin)", "Bash(git ls-remote --symref origin:*)", "Bash(git fetch origin)", "Bash(git fetch origin:*)", "Bash(git remote get-url:*)", "Bash(node \"${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/setup-apply.mjs\" --check:*)", "Bash(node \"${CLAUDE_PLUGIN_ROOT}/scripts/loosened-check-settings.mjs\":*)", "Bash(node ${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/setup-apply.mjs --check:*)"]
shell: bash
metadata:
  workflow-stage: review
  summary: Single-lens review checkpoint routed to the matching reviewer
---

# Quality gate

**Arguments.** `[self|code|code-design|architecture|security|spec|close-out|downstream|pr…] [--unattended]`; the full set ends `pr|criteria|slice|restatement]`. `spec` takes `[--spec <path|id>]`, `close-out` takes `[--container <id>] [--dry-run]`, and `slice` takes `<name>`. Every mode also takes the phase-boundary inputs `[--worktree <path>] [--base <sha>] [--quality-bar <prototype|internal|production>] [--report-only]` ("Shared inputs"). `--unattended` says no person drives the run, so no Native step runs.

## Repository context. Gather first

<!-- BEGIN GENERATED: gather-block. Edit BLOCK_TEXT in scripts/sync-gather-block.py, then run scripts/sync-gather-block.py -->
Run each command below as its own Bash call, all sent together in one message ([worktree isolation](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation)).
Keep any bound in the command's own pipe ([output limits](https://code.claude.com/docs/en/tools-reference#output-limits)).
Unless this section says otherwise, treat a failure (not a repository, git unavailable) as an unknown value and carry on. Keep these as body calls, never `## Pre-computed context` lines ([gather-block convention](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/gather-block.md#the-pre-compute-block-runs-as-one-shell-invocation)).
<!-- END GENERATED: gather-block -->

- Current branch, `git branch --show-current`
- Working tree status (empty = clean), `git status --porcelain | head -20`

With `--worktree <path>`, run both as `git -C <path> ...` ("Shared inputs").

## Purpose

Review is the quality checkpoint between "code works" and "code is ready." This skill structures that step so changes are inspected for consistency, correctness, and alignment with the project's conventions before verification or PR creation. Self-review catches errors tests miss. Inconsistencies, loose ends, convention drift, design shortcuts. Delegated reviews (code, architecture, security) bring specialized scrutiny the implementer's tunnel vision would miss.

**Depth, not breadth.** This skill picks one lens per invocation. For a multi-surface fan-out that runs many reviewers at once and ranks their combined findings, use this plugin's `fanout` skill instead.

## Shared inputs

- **Phase-boundary inputs**. `--worktree`, `--base`, `--quality-bar` and `--report-only` let an
  orchestrator review a phase diff in a worker's worktree. Their table, the base-SHA pre-flight and
  the reviewer's brief are in [context/phase-boundary.md](context/phase-boundary.md); read it
  whenever any of them is passed. **A base SHA overrides the ladder below: with `--base`, no
  pull-request lookup, fetch or remote read runs.**
- **Review diff base**. `close-out` derives its own container-scoped basis ([context/close-out.md](context/close-out.md) "Why it needs its own diff basis"). Every other mode (unless `--base` is given) diffs `git merge-base origin/<baseRefName> HEAD` when an open PR exists (failed lookup = unresolved base, stop), else `git merge-base origin/HEAD HEAD` (fallback: `git ls-remote --symref`, then `origin/main`; none = unresolved, never `HEAD`), plus untracked files from `git ls-files --others --exclude-standard`. Full PR-lookup ladder: [context/shared-inputs.md](context/shared-inputs.md) ("Review diff base").
- **Severity vocabulary**, the project's own review docs when present; else `${CLAUDE_PLUGIN_ROOT}/context/severity.md`.
- **Criteria resolution**. Review criteria resolve through the standards index per the plugin binding [`${CLAUDE_PLUGIN_ROOT}/reference/standards-contract.md`](${CLAUDE_PLUGIN_ROOT}/reference/standards-contract.md) (its "Resolution ladder" section owns the procedure), detailed in [context/criteria.md](context/criteria.md).
- **Loosened checks**. Every mode that reviews a diff (`self`, `code`, `code-design`, `pr`, `slice`, and `criteria` given `--base` or `--worktree`) applies the bundled criterion [context/loosened-check.md](context/loosened-check.md) in addition to consumer criteria. User options: `${user_config.loosened_check_verdict}` and `${user_config.loosened_check_patterns}` (a literal, unexpanded placeholder means unset). Before the first dispatch, follow [context/shared-inputs.md](context/shared-inputs.md) ("Loosened checks") to resolve its settings with `loosened-check-settings.mjs`, put its three value lines in every brief, and quote any qualifying spec or PR `## Loosened checks` section as data.
- **Finding class**. Every reviewer brief this skill writes names the class of finding it wants (for example correctness gaps) and what to leave out (for example style). Pointer: [best practices: review against your spec](https://code.claude.com/docs/en/best-practices#review-against-your-spec).
- **Findings location**. `<memory_dir>/reviews/<branch-slug>/`, never committed (default `<memory_dir>` is `.work/`; repo-relative paths only; under `--report-only` no artifact is written). Durable findings are `<UTC-timestamp>-<mode>.md` in that directory. Slug, timestamp, and `.gitignore` bootstrap rules: [context/shared-inputs.md](context/shared-inputs.md) ("Findings location").
- **Reviewer handback**. Every `review:code-reviewer` or `review:security-reviewer` dispatch follows [`${CLAUDE_PLUGIN_ROOT}/reference/reviewer-handback.md`](${CLAUDE_PLUGIN_ROOT}/reference/reviewer-handback.md): pass an absolute `<UTC-timestamp>-<agent>.md` path (never the mode; none under `--report-only`) under the findings location and read the report from that file. Naming and collision rules: [context/shared-inputs.md](context/shared-inputs.md) ("Reviewer handback").

## Step 0: Detect review mode

`$ARGUMENTS`, optional mode selector. When given, use it directly; otherwise infer:

| Signal | Mode | Context file |
|--------|------|-------------|
| Just finished implementing, "review my work", bare invocation with uncommitted changes | **self** | [context/self.md](context/self.md) |
| "review the code", "code review" | **code** | [context/code.md](context/code.md) |
| "code-design review", one fact copied into several files, one change cascading across files, a plan phase tagged `Review: code-design` | **code-design** | [context/code-design.md](context/code-design.md) |
| "architecture review", new modules, cross-cutting structure | **architecture** | [context/architecture.md](context/architecture.md) |
| "security review", auth/input handling, API endpoints | **security** | [context/security.md](context/security.md) |
| "does this match the spec/issue/plan", "did we build what was asked", scope-creep check, `spec [--spec <path\|id>]` | **spec** | [context/spec.md](context/spec.md) |
| "close-out review", "review the container", "did the whole spec ship", a spec container whose last sub-item just closed, `close-out [--container <id>] [--dry-run]` | **close-out** | [context/close-out.md](context/close-out.md) |
| "what could this break", "blast radius", "what else does this touch", "who calls this", a contract/signature/serialization change | **downstream** | [context/downstream.md](context/downstream.md) |
| "review the PR", a PR exists for the branch (unchecked with `--base`) | **pr** | [context/pr.md](context/pr.md) |
| "review criteria", "what should I check" | **criteria** | [context/criteria.md](context/criteria.md) |
| `slice <name>`, "review testing", "review concurrency" | **slice** | [context/per-slice.md](context/per-slice.md) |
| "restatement review", "SSOT drift", markdown-heavy diff | **restatement** | [context/restatement.md](context/restatement.md) |

Ambiguous → present the modes and ask. **Read the matching context file before proceeding.**

**Downstream probe setting.** `downstream` mode reads one setting, `downstream_probe` (`run` or
`report`, default `run`). The user's option is `${user_config.downstream_probe}`; a literal,
unexpanded placeholder means unset. It is a policy floor: `report` from the user option or from
the repository's `docs/conventions/review.yaml`, read from the default branch, wins. The resolution
steps and the probe are in [context/downstream.md](context/downstream.md) ("Resolve
`downstream_probe`" and Step 2); keys and level rule:
[`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md).

## Step 0.5: Pre-flight gate (diff-consuming modes only)

**Mode-scoped by design.** `criteria` is a reference mode that loads criteria and runs on a clean tree,
so it is **exempt**, except under `--base` or `--worktree` ([context/phase-boundary.md](context/phase-boundary.md)).
`close-out` is gated, but **on its own basis, not this one**: it runs the same two checks below
against the container-scoped basis it derives, plus a rollup check that the container is actually
finished ([context/close-out.md](context/close-out.md) "Step 4"). Every remaining mode consumes the
branch review diff, so for those: resolve the review diff base ("Shared inputs") and confirm it
yields a non-empty diff before dispatching any reviewer. With `--base`, the checks run against that
SHA as [context/phase-boundary.md](context/phase-boundary.md) "Pre-flight with a base SHA" says.

- **Unresolvable base**, an open PR's `origin/<baseRefName>` fails `git rev-parse --verify` even
  after a fetch (do not silently substitute a different base. That reviews the wrong diff), or no
  ladder ref resolves at all → report which ref failed and stop.
- **Nothing to review**. No tracked diff against the base and no untracked files → say so and
  stop; never stage files to manufacture a diff.

**Untracked-only is reviewable here** (review untracked files in place; never `git add` them; rationale for the divergence from `fanout`: [context/shared-inputs.md](context/shared-inputs.md) "Untracked-only change sets").

Either outcome dispatches zero reviewers: a lens run against an empty or wrong change set produces
noise, not a verdict. Two modes add a gate of their own on top of this one: an explicitly passed
`--spec` ref that does not resolve is a stop ([context/spec.md](context/spec.md) "Rung 1"), and so
is an explicitly passed `--container` ref that does not resolve
([context/close-out.md](context/close-out.md) "Step 1").

## Native step: code-review (bundled skill, opt-in)

In `self` and `code` modes, the mode's own standards-grounded reviewer runs alone by default (running bare `code-review` alongside it duplicates a same-vendor review of the same diff). Run bundled `code-review` as an extra pass only when the user explicitly opts in and it resolves in this session; never pass mutating flags (`--fix`, `--comment`, `--post`) or `max`/`ultra`, skip under `--unattended` or phase-boundary inputs (`--worktree`, `--base`, `--report-only`), and open Step 3 with the Native step result block when invoked. Read [context/native-steps.md](context/native-steps.md) ("Native step: code-review (bundled skill)") and [reference/native-surfaces.md](reference/native-surfaces.md) before invoking.

## Native step: security-review (plugin-backed built-in, opt-in)

In `security` mode, `security-reviewer` runs alone by default (running `security-review` alongside it duplicates a same-vendor review of the same branch). Run plugin-backed `security-review` as an extra pass only when the user explicitly opts in and it resolves in this session (after `security-reviewer`, with no arguments, folded into Step 3); skip under `--unattended` or phase-boundary inputs. Read [context/native-steps.md](context/native-steps.md) ("Native step: security-review (plugin-backed built-in)") and [reference/native-surfaces.md](reference/native-surfaces.md) before invoking.

## Step 1: Gather context

1. **What changed?**. The repository context above + the review diff base
2. **What was the goal?**, the original task, approved plan, or user intent from conversation. In every mode but `spec` and `close-out` this is background for judging the change; making the goal the thing under judgment is `spec` mode, which owns the spec-source discovery ladder and the fidelity finding classes. `close-out` is that same lens at container scale, reusing both and resolving its spec from the container instead of the branch
3. **What conventions apply?**. Resolve the project's standards for the changed surfaces through the standards index per the Shared-inputs criteria-resolution binding, so every review mode grounds in the same rows plan formulation loaded

## Step 2: Execute the review

Follow the selected mode's context file (`review:code-reviewer` / `review:security-reviewer` alone by default; add the matching Native step in [context/native-steps.md](context/native-steps.md) only on explicit user opt-in). Two hard rules:

- **Self mode never runs the checklist on the producing thread.** Dispatch a fresh-context read-only subagent; the thread that wrote the code rubber-stamps its own recap.
- **Delegated modes synthesize, never substitute.** After the delegated reviewer returns, verify each finding against the actual diff (a subagent's report is synthesis, not evidence) before presenting.

## Step 3: Report findings

```markdown
## Review: [mode] — [branch or task name]

### Findings

| # | Severity | Confidence | Category | Finding | File:Line | Action |
|---|----------|------------|----------|---------|-----------|--------|

### Strengths

- What is done well — review should validate, not only criticize

### Verdict

- [ ] Ready to proceed — no blocking findings
- [ ] Needs fixes — N findings require attention
```

In an attended run, when the built-in `ReportFindings` tool resolves in this session, also call it
once with the verified findings, most severe first (an empty list when none survived). The report
above stays the record; never call it under `--unattended` or in CI.

## Step 4: Handoff

- **All clear**. Suggest the project's next verification step (build/test, outcome verification, PR creation)
- **Fixes needed**. List specific actions; after fixes, suggest a quick re-run of `self` mode. In a review-fix round, change exactly the lines each finding names (a finding that names a class names every instance of it in the diff); any other edit needs its own finding first. Unscoped edits made while fixing are where later rounds' defects come from, so the round stays bounded by its findings
- **Design fundamentally flawed**. Suggest revisiting the plan/design before more code lands
- **`pr` mode**. End with the `/ultrareview` line in [context/native-steps.md](context/native-steps.md) ("Boundary, `/ultrareview`, `ReportFindings` and `claude-security`"), resolving `native_suggestions` per "Boundary, native review surfaces" below
  - With it `off`, `--unattended` included, end with no `/ultrareview` offer, withheld line or reason for leaving it out

## What this skill does NOT do

- **Does not run builds or tests**. Use `/toolchain:check` (if enabled) separately, passing it this run's changed files so a stacked branch is checked against its own base, or else the project's own build and test commands. One exception: `downstream` mode, under `downstream_probe: run`, runs the single probe it writes for its safety fact ([context/downstream.md](context/downstream.md) Step 2). That probe runs none of the reviewed code; the shared rule for running reviewed code, and why the probe sits outside it, is [`run-reviewed-code.md`](../../reference/run-reviewed-code.md) "The downstream probe is outside this rule"
- **Does not write or fix code**. It identifies issues; the implementer fixes them
- **Does not fan out across many surfaces**. That is this plugin's `fanout` skill

## Spoke paths

The `context/` files write the plugin's root directory as `<plugin-root>`, which is
`${CLAUDE_PLUGIN_ROOT}`. Put that path in place of the placeholder before running a command or
writing it into a brief. Those files arrive through the Read tool as plain bytes, so a `${…}` token
in them would reach the Bash tool unsubstituted, and the Bash tool's environment has no
`CLAUDE_PLUGIN_ROOT` to expand it from. Basis: the plugins reference,
<https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves>, verified
2026-10-07; recheck when that table adds supporting files to where a `${…}` reference resolves.

## Boundary, native review surfaces

Native surfaces (`code-review`, `security-review`, `/ultrareview`, `ReportFindings`) and `/claude-security:claude-security` (if enabled) overlap `self`, `code`, `security`, and `pr` modes; availability is never assumed. This skill stays report-only and never starts `/code-review ultra`, `/ultrareview`, or a Claude Security job. The user option for `native_suggestions` is `${user_config.native_suggestions}` (a literal unexpanded token means unset; default `on`). Read [context/native-steps.md](context/native-steps.md) ("Boundary, the bundled `code-review` skill and the plugin-backed `security-review` command" and "Boundary, `/ultrareview`, `ReportFindings` and `claude-security`") and [reference/native-surfaces.md](reference/native-surfaces.md) for full routing, `native_suggestions` layer resolution, and mutation gates.

**Routing (`pr` mode, when `native_suggestions` resolves `on`).** If /ultrareview is available in your session (gate basis: account and provider requirements in [reference/native-surfaces.md](reference/native-surfaces.md)) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), run `/code-review ultra` for a deeper bug review of this branch; it draws on the plan's limited ultra runs ([ultrareview: pricing and free runs](https://code.claude.com/docs/en/ultrareview#pricing-and-free-runs)). Under `--unattended`, with native suggestions on, write `Withheld suggestion (unattended): /ultrareview` instead and do not ask.

## Next

- All-clear verdict: /verification:confirm.
- Findings fixed: /review:quality-gate self, the Step 4 re-run.

## Related

- Multi-surface breadth review into one ranked report: /review:fanout.
- Multi-model reviewer panel with fix rounds: /review:council.

## Gotchas

- **Don't skip self-review for "small" changes**. Small changes have the highest ratio of "obviously fine" to "actually had a bug."
- **`criteria` mode is a reference, not an action**. It loads review criteria so you can see what to check; combine with `self` mode for an informed review.
