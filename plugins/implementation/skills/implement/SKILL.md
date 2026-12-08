---
description: "Inline code changes with validation: TDD, build/test check, green commits, route to planning if approach breaks. Use when about to write code, refactor, fix a bug, rewrite, migrate, port, change config, or execute/apply an approved plan ('implement this', 'fix this bug', 'make this change'). Not for workers: /implementation:implement-dispatch."
argument-hint: "[feature|fix|refactor|replace|config] [task]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: implement
  summary: Execute approved plans with TDD, incremental validation, and green commits
---

# Implement

**Arguments.** `[feature|fix|refactor|replace|config] [task]`. e.g., /implementation:implement, /implementation:implement feature, /implementation:implement fix login-bug, /implementation:implement refactor, /implementation:implement replace legacy-parser

## Repository context. Gather first

<!-- BEGIN GENERATED: gather-block. Edit docs/conventions/gather-block/block.md, then run scripts/sync-gather-block.py -->
Run each command below as its own Bash call, all sent together in one message ([worktree isolation](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation)).
Keep any bound in the command's own pipe ([output limits](https://code.claude.com/docs/en/tools-reference#output-limits)).
Unless this section says otherwise, treat a failure (not a repository, git unavailable) as an unknown value and carry on. Keep these as body calls, never `## Pre-computed context` lines ([gather-block convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/gather-block/README.md#the-pre-compute-block-runs-as-one-shell-invocation)).
<!-- END GENERATED: gather-block -->

- Current branch, `git branch --show-current`
- Working tree status (empty = clean), `git status --porcelain | head -20`
- Recent commits, `git log --oneline -5`
- Uncommitted changes, `git diff --stat HEAD | tail -1`

## Purpose

Implementation is where plans become code. This skill structures the execution phase so changes are made incrementally, validated continuously, and abandoned early when the approach isn't working, rather than pushing through a broken implementation and discovering problems at PR time.

It sits between planning and verification: exploration and external research provide understanding, a planning pass produces an approved plan, this skill executes it with discipline, and the companion skills in the `testing` and `verification` plugins (`/testing:plan` (if enabled), `/testing:write` (if enabled), `/testing:fix-failing` (if enabled), `/verification:confirm` (if enabled)) validate the result when those plugins are enabled.

**Philosophy**: cost of a mid-implementation replan is minutes; cost of discovering a flawed approach at PR review is hours. Validate incrementally, commit at checkpoints, and route back to planning the moment something feels wrong.

## Progress tracking

Track skill Steps 0–5 in-session via the task list. Durable progress lives in the plan artifact itself (phase tags, `- [ ]` step boxes) plus the handoff notes written at phase boundaries (Step 4). Do not mirror progress into a second checklist file. Placement per the lifecycle artifact protocol ([`${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md`](${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md)): the plan artifact is `<memory_dir>/<slug>/PLAN.md` (default `.work/`), never committed; handoff notes are under `<memory_dir>/handoffs/` (default `.work/handoffs/`).

## Arguments

`$ARGUMENTS`, optional mode or task description.

## Step 0: Detect Execution Mode

In fix and config modes, hold to the scope discipline: do the simplest thing that works, edit a file surgically rather than rewriting it when the result is the same, and add no features, abstractions, or cleanup the task does not require. A feature follows `integration_posture` below, and so do fix and config when it resolves `day-one`; a refactor keeps the plan's scope. Proceed without prompting.

**Data boundaries.** Check and narrow values where they enter the system (request bodies, files read, other services' responses) into the types the code works with, and past that point rely on those types instead of checking them again. Pointer: the "Overeagerness" section of Anthropic's prompting best practices ([claude-prompting-best-practices#overeagerness](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices#overeagerness)).

Parse conversation context to determine execution mode. Mode shapes which context file to consult and how to structure the work.

| Signal in conversation | Mode | Context file |
|----------------------|------|-------------|
| Approved plan from a planning pass exists | **Feature** | [context/feature.md](context/feature.md) |
| Bug report, error diagnosis, or "fix" in conversation | **Bugfix** | [context/bugfix.md](context/bugfix.md) |
| Structural change, "refactor", "rename", "reorganize" | **Refactor** | [context/refactor.md](context/refactor.md) |
| A new implementation takes over from an old one that must behave the same: "rewrite", "migrate", "port", "replace X with Y" | **Replace** | [context/replace.md](context/replace.md) |
| Non-code changes (docs, config, YAML, markdown) | **Config** | Lighter workflow, no context file needed. Verification is not lighter: even non-code changes break builds (`.editorconfig` changes, project-file modifications, markdown lint), so invoke `/verification:confirm` (if enabled) via the Skill tool for these too (otherwise run the project's build, test and lint and say once that the `verification` plugin would add outcome verification) |

If `$ARGUMENTS` specifies a mode (`feature`, `fix`, `refactor`, `replace`, `config`), use that. Otherwise infer from context. If ambiguous, ask.

**Detect orchestration mode** (distinct from implement execution mode above). Signals for orchestrated execution: the session runs autonomously (a goal/loop harness with no human in the turn cycle), the approved plan routes phases to worker subagents, or `code_writing` resolves `dispatch`. When any holds, after Step 1's prerequisite check passes, invoke `/implementation:implement-dispatch` via the Skill tool and follow its dispatch cadence for those phases instead of the Step 2 inline cadence; under `dispatch` that is every phase, since implement-dispatch writes worker rows for the phases the plan leaves to the main session. Interactive sessions with no worker routing and `code_writing` resolved `inline` use the classic inline cadence below. Step 1 runs in every mode; orchestrated dispatch does not skip the branch / plan / dirty-tree preflight.

**`code_writing`.** Resolve it once per run, here, from three layers, lowest first: the default `inline`; the user's option, `${user_config.code_writing}` (a literal, unexpanded placeholder means unset); and the `code_writing` key of the repository's `docs/conventions/implementation.yaml`, which wins when set, read under the root rule in [`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md). A value other than `inline` or `dispatch` is named with its file or option, the key and the value, and that layer is dropped: the repository's valid value still wins over an invalid user value, and an invalid repository value resolves the default `inline`, never the user's value. Report one line, for example `code_writing: dispatch (docs/conventions/implementation.yaml)`. With no approved plan (a trivial change Step 1 lets through without one), there are no phases to hand out, so the inline cadence runs and the report line says so.

**`integration_posture`.** This decides how far the change reshapes the code around it. With an approved plan, follow the plan's scope and do not resolve the key: `/planning:plan` (if enabled) already read it and wrote any redesign into the plan as work items, so report `integration_posture: plan governs`. With no approved plan, resolve it once the mode is known, from three layers, lowest first: the default `by-kind`; the user's option, `${user_config.integration_posture}` (a literal, unexpanded placeholder means unset); and the `integration_posture` key of the repository's `docs/conventions/implementation.yaml`, which wins when set, read under the root rule in [`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md). A value other than `by-kind`, `day-one` or `minimal` is named with its file or option, the key and the value, and that layer is dropped: the repository's valid value still wins over an invalid user value, and an invalid repository value resolves the default `by-kind`, never the user's value. Report one line, for example `integration_posture: minimal (docs/conventions/implementation.yaml)`. Then apply it by mode:

| Mode | `by-kind` | `day-one` | `minimal` |
|---|---|---|---|
| Feature | day-one redesign | day-one redesign | minimal |
| Fix, Config | minimal | day-one redesign | minimal |
| Refactor | plan scope, behavior unchanged | plan scope, behavior unchanged | plan scope, behavior unchanged |

A day-one redesign changes the code the work lands in until it reads as though the new behavior had been part of the original design: move, rename, merge or split what that code already has, instead of adding a branch or a flag beside it. It stays inside the files the change already touches and leaves behavior outside the task unchanged. Minimal is the scope discipline at the top of this step.

When the mode signals conflict (a "fix" that adds a capability, a config edit that changes code paths) and no argument names the mode, an interactive run asks. A non-interactive run (no human in the turn cycle) takes `minimal` for the change, whatever the resolved value, and appends a deviation entry to `DEVIATIONS.md` in this work's memory slice (`<memory_dir>/<slug>/`, default `.work/`), typed per `/implementation:implement-dispatch` "Divergence in non-interactive runs": plan said nothing (no approved plan), found the conflicting signals, chose `minimal`, revisit at PR review.

**`refactor_compat`.** In refactor mode the user's option is `${user_config.refactor_compat}` (a literal, unexpanded placeholder means unset); [context/refactor.md](context/refactor.md) resolves it against the repository file and states what each value does with the old shape.

**Read the relevant context file** for mode-specific guidance before proceeding.

## Step 1: Prerequisite Check

Before writing code, verify the knowledge base:

- **Is there an approved plan?** If yes, use it as execution roadmap. If no plan exists and the diff will not be quick to review or cheap to retry (a new project, a cross-cutting change), suggest locking the contract first: `/planning:interview` (if enabled) (it hands off to `/planning:plan` (if enabled)), otherwise whatever interview or plan skill the consuming setup provides (check what's actually available; never invent skill names). A change whose diff will be quick to review and cheap to retry proceeds without a formal plan (a diff that adds types, public contracts, or module boundaries is not cheap to retry and still takes the interview); review the diff and align on it afterward, and if the diff turns out not to be quick to review, stop and route back to the interview (`/planning:interview` (if enabled))
- **Is the plan ready?** When a PLAN.md exists, invoke `/planning:plan ready <PLAN.md>` (if enabled) via the Skill tool before the first edit. On a non-zero exit, stop: name each criterion its `failing=` line lists and route back to `/planning:plan` (if enabled); write no code. Without the planning plugin, say the readiness check could not run and confirm the plan is approved before any edit. The no-plan path above skips this
- **Is the branch correct?** Check the branch gathered above. If on the default branch (`main`/`master`) and the project's workflow expects feature branches, stop and create one following the consuming project's branch-naming convention (check its `CLAUDE.md` / `AGENTS.md` / rules; `<type>/<description>` is a common default). Create it the way the consuming project's instructions say (its worktree tool, a script, or `git checkout -b <branch>`); when they name no route, use `git checkout -b <branch>` or `/source-control:worktree` (if enabled)
- **Are there uncommitted changes?** If dirty working tree with unrelated changes, flag it, don't mix concerns in one commit
- **Is the base current?** Before the first build or test run, fetch the base branch and bring this branch onto it the way the project integrates (merge or rebase; a brief or user instruction that forbids either wins), so a failure in that first run belongs to the real base and not to a stale copy. With no remote, or a failed fetch, say so in one line and carry on

**Paved paths, read before the first edit.** Resolve the standards index (`docs/standards/README.md`, unless the repository's `docs/conventions/standards.yaml` sets `standards_dir`). When it has a `paved-path` row, read the entries for the concerns the paths you are about to edit touch, and only those; do not load the rest of the file. An entry is the established way for its concern: follow it, and when the work replaces it, say so and propose the entry change, never writing the entry here: hand it to `/discipline:reuse-or-replace` (if enabled), the one skill that writes entries; otherwise describe the entry change in the completion summary and say once that the `discipline` plugin would propose it. A plan's per-phase criteria lines still win over an entry. With no index or no `paved-path` row, do nothing extra. Also read the repository's review-criteria index, `docs/review/README.md` at the resolution root when present, as the standards contract's "Review-criteria index" paragraph directs ([Resolution ladder](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/standards/README.md#resolution-ladder)), loading only the files its rows match to the paths you are about to edit. This skill carries no copy of the standards contract: it resolves the index by this path rule.

## Step 2: Execute with Incremental Validation

Core execution loop. Key discipline: **validate after each logical block, not just at the end.**

### Execution cadence

1. **Implement one logical block**. A single concern, function, class, or feature slice. Not the entire plan at once. When the block declares or changes a type (a record, a union, a parse function's result, a field's type), first read [`${CLAUDE_PLUGIN_ROOT}/reference/type-discipline.md`](${CLAUDE_PLUGIN_ROOT}/reference/type-discipline.md) and make the decision its matching row names, applying the language idioms below, because the code settles the casts, entry-point parses and exhaustive branches that a design, when there was one, never saw. When the block adds or changes code that runs at runtime (a service, handler, worker, CLI, hook or script), first read [`${CLAUDE_PLUGIN_ROOT}/reference/observability.md`](${CLAUDE_PLUGIN_ROOT}/reference/observability.md) and write the block's logging, telemetry and error handling by its rules
2. **Build check**. Invoke `/toolchain:check` (if enabled) (via Skill tool) for the affected ecosystem after each block; otherwise run the project's own build/test command directly. Catch compilation errors immediately, not after 5 files of changes. In non-interactive runs, tier the in-loop cost: typecheck/compile and the touched test files run per block; the broader affected-ecosystem test suite runs at phase boundaries and Step 5. Early detection stays, redundant full-suite passes go
3. **Test (TDD by default)**. Invoke `/tdd:principles` (if enabled) via Skill tool **before writing the first test** for authoritative guidance on what to test, which testing style fits (output/state/communication), and when to mock. Then follow Red-Green-Refactor **one test at a time**: write a single failing test for the smallest slice of behavior, confirm it fails (red), implement the minimum to pass (green), refactor. Then move to the next slice. **Minimum to pass means the smallest correct implementation, not the smallest text that turns the bar green**. Never hardcode the test's expected values, special-case its inputs, or weaken an assertion; if a test seems wrong, fix the test deliberately and say so. **Do not write all tests upfront**. Writing one at a time keeps each red signal observable (proving the test can fail before code makes it pass) and stops you over-fitting code to tests written against a design that doesn't exist yet. TDD is the fallback when the consuming project does not declare another testing cadence. Skip only when genuinely impractical (e.g., pure infrastructure wiring with no testable logic, or UI rendering with no logic behind the seam), or when project policy says otherwise. A consumer can opt out in its `CLAUDE.md` / rules, for example: `Use tests-after for implementation work; do not use test-first TDD.` That project policy overrides this fallback and the mode context guidance
4. **Fewer-lines check**. In every mode, before a block counts as done, ask whether it could say the same thing in fewer lines with identical behavior, and shrink it if so before the commit checkpoint. It applies to the result `integration_posture` calls for, a `day-one` redesign included, and never argues against the reshaping. It runs here because lines beyond the task's behavior and criteria are otherwise caught only in review
5. **Commit checkpoint**. Commit after tests pass. Each commit represents a green state; message shape and granularity are in "Commit discipline" below. The one exception is a declared span: a phase whose plan carries a `**Planned breakage:**` line (`<build | tests | lint> red until Phase <M> for <paths or test filter>: <reason>`) opens a span that ends when Phase `<M>` lands. At the span's first block, record the failure set the named step produces before any edit, so later failures can be told apart from ones already there. Inside the span a red commit is allowed only when every new failure lies in the declared paths or test filter; its body names the span (`Planned breakage: tests red until Phase 3 for tests/billing/`). Any failure outside the declaration is a real failure: stop and handle it under "When to break the cadence", and never widen the declaration to cover it. Without a declaration there is no planned breakage, and every commit is green
6. **Repeat** until the plan is complete

**Language idioms (type decisions).** This skill's language idioms come from the consuming repository: a file it declares for the language the block is written in. Before the first type decision in a language, find the language and its idioms file by the steps in [`${CLAUDE_PLUGIN_ROOT}/reference/ecosystem-resolution.md`](${CLAUDE_PLUGIN_ROOT}/reference/ecosystem-resolution.md). An idioms file is a language convention, so its record is the standards index row whose Applies-when clues match the block's files. Resolve it once per language per run, and name the file wherever a type decision follows it. When nothing resolves, print `language idioms: none declared for <language>`, or for an unattended tie `language idioms: unresolved tie for <language>: <candidates>`, followed by what was read, and apply the type rules alone with that language's own sum types, narrowing and exhaustiveness check. That line is required output, even when the type rules alone settle the decision: print it at the first type decision in that language and again in the final report, so a reader can tell a run that found no idioms file from one that never looked. This plugin ships no idioms file, and the skill never reads a language page another plugin ships.

**Multi-site step (lever check)**. Before a block that applies one change at three or more sites (a judgment call: count the sites that get the same edit, not the files the block touches), invoke `/discipline:script-the-deterministic-work lever-check <block summary>` (if enabled) via the Skill tool. It resolves `lever_scope`, reports the supplying layer, and answers `build-a-lever` or `edit-by-hand` with its reason; follow the answer. When it is not among the available skills (the discipline plugin ships disabled), apply its `deterministic` rule here: build a lever only when the change is mechanical, meaning each site's edit follows from that site's text alone, and say in one line that the lever check ran on `deterministic` because the discipline skill was unavailable. With `build-a-lever`, edit the first site by hand, run the lever on a clean copy of that site, and diff the two; fix the lever until they match. Then run the lever again on its own output for that site and expect no diff, since a lever that changes its own output cannot be rerun safely after a partial run; then run it on the remaining sites. The lever's run goes through the same build check and commit checkpoint as any other block.

**Per-unit check (`per_unit_check`)**. Once the lever or the hand edit is ready, apply it unit by unit (a unit is one site, or one file when the change touches several sites in it) under this key. Resolve it the first time a multi-site block runs, from three layers, lowest first: the default `pilot`; the user's option, `${user_config.per_unit_check}` (a literal, unexpanded placeholder means unset); and the `per_unit_check` key of the repository's `docs/conventions/implementation.yaml`, which wins when set, read under the root rule in [`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md). A value other than `pilot` or `every` is named with its file or option, the key and the value, and that layer is dropped: the repository's valid value still wins over an invalid user value, and an invalid repository value resolves the default `pilot`, never the user's value. Report one line, for example `per_unit_check: every (docs/conventions/implementation.yaml)`.

- `pilot`: apply the change to a small first batch of units, run the build check and the tests covering them, and fix the lever or the edit until that batch is green. Then apply it to every remaining unit and run one check over all of them at the end. Size the batch from the "Run Claude from a script" section of the Claude Code best practices, which says how many files to try before running the rest ([best-practices#run-claude-from-a-script](https://code.claude.com/docs/en/best-practices#run-claude-from-a-script)). A failure in the final check is handled under "When to break the cadence", not by re-running the whole set.
- `every`: run the build check and the affected tests after each unit, and move on to the next unit only once that check passes.

Either way the commit checkpoint follows the last green check.

**Revert a unit that does not move the check**. When a block was meant to turn a failing check green or change how it fails, and the check reports the same result after the block as before it, revert the block to the last green commit instead of patching forward, then try the next hypothesis; inside a declared planned-breakage span (Execution cadence item 5) revert to the start of that span instead.

**Integration-first within a multi-layer phase**. Build the integration slice end-to-end first and verify it runs before fanning out across layers; it is the cheapest form of the Step 3 "plans are hypotheses" experiment.

### When to break the cadence

- **Build fails** → fix immediately. Don't add more code on top of broken code
- **Test fails unexpectedly** → investigate. An unexpected failure may signal a flawed approach, not just a bug
- **Scope creep** → if implementation reveals the task is bigger than planned, stop and replan. Route back to the planning skill (invoke `/planning:plan review` (if enabled) via the Skill tool) rather than expanding scope silently
- **Too-big-and-foggy (not just bigger)** → if implementation reveals the work is a sprawling set of still-undecided, not-yet-phrasable questions rather than a scoped change, stop building and tell the user to run `/planning:interview` (if enabled); otherwise list the open questions and say once that the `planning` plugin would interview them. The interview escalates to `/planning:wayfind` (if enabled) when the effort outgrows one session. Guide, never auto-switch

### Commit discipline

- **Commit after tests pass**. Each commit is a green commit to return to, except a red commit inside a declared planned-breakage span (Execution cadence item 5)
- **Default delivery order**. Commits that delete code go ahead of the commits that build on what is left, and in a fix the commit holding the failing test goes ahead of the fix itself. Under a project-declared tests-after cadence the failing-test commit is optional. A baseline (a benchmark run, a captured output) is captured in a commit ahead of the change it measures, since a baseline taken after the change measures the changed code and cannot show what moved; the test is whether the change claims a difference against earlier behavior. A scaffold (the empty module, the wiring, the interface) lands ahead of the feature built on it, so the scaffold's commit is checked green alone and a failure in the feature's commit belongs to the feature; the test is whether the feature's commit would otherwise mix new structure with new behavior (pstack's `sequence-verifiable-units` principle)
- **Separate structural from behavioral commits**. A rename/extract gets its own commit, separate from new features (Tidy First: "make the change easy, then make the easy change")
- **Commit before running a simplify pass**. Your working code is a known-good commit to return to. If simplification introduces a bad change, revert cleanly
- **Stage specific files**. `git add <file>`, never `git add -A` or `git add .`
- **Fix the finding, never silence it**. Do not add a lint or type-checker suppression to turn a check green. The one exception is a false positive you have shown to be one: its suppression line names the rule id, where the tool's syntax can name one, and states why the finding is wrong there. A project's own instructions override this rule where they say otherwise
- **Follow the consuming project's commit-message convention** (check its `CLAUDE.md` / rules; Conventional Commits is a common default). On squash-merge workflows, feature-branch messages matter less than the final squash subject

### Dependency direction

When implementing across components, respect the project's own dependency direction. Implement the depended-upon components before the ones that depend on them, so each compiles against something that already exists.

## Step 3: Divergence Detection

Most important discipline in execution. Plans are hypotheses, implementation is the experiment.

Watch for divergence signals at every step: a build error that suggests the approach won't work, a dependency or API that behaves differently than planned, complexity well past the estimate, a workaround written to make the plan fit, an edge case the plan missed, or a newer or better option. At the first one, stop writing code and read [context/divergence.md](context/divergence.md): the design signals, the Minor, Moderate and Major severity ladder, the non-interactive fork and the opt-in deviation log.

## Step 3.5: Scope-fence drift detector (run at every decision boundary)

**When**: at each phase boundary, at each worker-agent return (its `discoveries:`, its `open_questions:` and any `problems:` entry that is not a STOP), and before proposing any action not literally in the approved plan's work items.

**Discipline**: classify every proposed action against the plan before announcing it to the user. Three categories:

| Category | Definition | Action |
|---|---|---|
| **Plan work-item** | Literally appears in the plan's work-items list | Execute; report at phase boundary |
| **Plan-tagged fallback / execution-shape item** | The plan itself pre-tagged it as a contingency or execution-shape choice | If a fallback: surface to the user with `AskUserQuestion`, confirm/override/drop. If pre-approved execution shape: execute |
| **Invented mid-implement** | Not in the plan at all; surfaced by an agent return, anomaly, or implementation discovery | Stop. Classify (briefed-via-other-phase / plan-fallback / pure-invention / scope-expansion). Surface to the user with category tag + `AskUserQuestion`, separately from plan-anticipated items |

A worker's `discoveries:` entry is a finding, not a proposed action: grade it on the Step 3 ladder, report it to the user, and type it in `DEVIATIONS.md` as `/implementation:implement-dispatch` step 5 does (`discovery` or `plan-confirmed`). This table classifies only an action the run itself proposes, including one a discovery prompts.

**Non-interactive runs** (nobody to answer `AskUserQuestion`): never ask, and never do an invented item. Append it to `DEVIATIONS.md` as a `human-decision` entry naming its category, and leave it for Step 5's fold-back.

**Anti-pattern (canonical failure mode)**: batching invented follow-up actions with plan-anticipated items in one proposal. User pushback on the batch is structurally ambiguous. "drop both" reads as "drop all my proposals"; silent over-correction drops plan-anticipated work. Always separate categories at proposal time.

**Over-correction guard**: when the user pushes back on N proposed actions (≥2), do not silently drop all of them. Use `AskUserQuestion`:

```text
Q: You pushed back on N actions. Drop which?
Options:
- All N (drop everything I proposed)
- Only invented items (preserve plan-anticipated work)
- Specific items: <enumerate by category>
```

If the trap fires, document it in this session's retro. Surface it as an input to `/session-flow:retro` (if enabled); otherwise note it in the completion summary.

## Step 4: Task Tracking and Phase-Boundary Handoff

For non-trivial implementations (3+ steps), track each major logical block from the plan as a task in the harness task list, marking a block complete only after its tests pass. A block not done stays listed as `skip: <reason>`, never removed. Skip this for trivial single-step implementations.

### Phase-boundary discipline (the durable layer)

At every phase boundary (the phase's sanity check passes), and before a mid-phase pause, read [`${CLAUDE_SKILL_DIR}/context/phase-boundary.md`](context/phase-boundary.md) and run it: where the durable record lives, the phase-boundary review for a `Review:` tag (with [`${CLAUDE_SKILL_DIR}/context/phase-review.md`](context/phase-review.md)), and the four-item ritual (verify then mark, status summary, commit, route the continuation last). Values it uses, resolved here: `<plugin-root>` is `${CLAUDE_PLUGIN_ROOT}`; the `verify_mechanical_phases` user layer is `${user_config.verify_mechanical_phases}` (unexpanded means unset).

## Step 5: Completion and Handoff

When all planned work is done:

1. **Final build check**. Invoke `/toolchain:check` (if enabled) via the Skill tool for all affected ecosystems; otherwise run the project's own build/test command
2. **Run all affected tests**. Include the tests you wrote and any tests your changes could impact. This end gate is always green: a planned breakage declaration covers only the span it names, never the completed work, so a failure still present here is a failure
3. **Advisory mutation run**. Once the change is committed (the audit's default scope is the committed diff, and it stops on an uncommitted target file), invoke `/mutation-testing:audit --persist-findings` (if enabled) via the Skill tool, with no scope argument, `--paths`, `--full` or `--exercised`, so it mutates this change's diff. It is advice, never a gate: whatever the score, survivors or a refusal (red baseline, no test command, an uncommitted target file), report the score, the survivor count and the persisted findings path, or the refusal and its reason, then continue to the next item; the persisted survivors are what `/review:fanout fix` (if enabled) or `/testing:write` (if enabled) acts on. The one outcome that is not advice is a run that reports it could not restore tracked source: surface it and stop before review, since the tree is no longer the one that was tested. When the `mutation-testing` plugin is not enabled, run nothing, but keep this item in the report as not run, saying once that the `mutation-testing` plugin would check whether the change's tests detect injected faults. To check the new tests against realistic hand-written bugs rather than generated mutants, suggest `/mutation-testing:seed-faults` (if enabled); this step does not run it
4. **Deviation fold-back**. When a `DEVIATIONS.md` exists for this work (the non-interactive fork wrote one, or the session opted in per Step 3), read it now and emit one plan-amendment bullet per unresolved deviation or human-decision entry: what the plan should say next time, or what still needs a person. The log is the run's memory; a completion that never reads it back hands the PR reviewer deviations the author already knew about. Write the bullets into PLAN.md as dated pivot notes on the sections they amend, per `/planning:plan` (if enabled) "Mid-flight pivots", then repeat them in the handoff summary
5. **Hand off to the pre-PR sequence**. Hand off, do not re-order: that sequence owns the step order (invoke `/session-flow:workflow pre-pr` (if enabled) via the Skill tool to read it; otherwise follow the consuming setup's own pre-PR checklist). Its order puts **review before outcome verification**, because the simplify pass sits between them and outcome verification must judge the code that ships. So: first suggest the Test-stage checks the change still needs beyond the affected tests above (coverage, test quality, end to end: the outcomes under Next), then the project's review flow (`/review:quality-gate` (if enabled); otherwise the consuming setup's review step), then `/verification:confirm <PLAN.md path>` (if enabled) for outcome verification once the diff is final, handing it the plan path from Progress tracking when a plan exists, so a fresh session reads the Brief (when the `verification` plugin is enabled), then the PR (`/source-control:pull-request` (if enabled); otherwise whatever the consuming setup provides. The user controls timing). Do not commit-and-push unilaterally, final staging and PR creation belong to that flow. A run that ends without outcome verification against the Brief's outcome criteria (no `/verification:confirm` (if enabled)) states in the handoff summary, or in `DEVIATIONS.md` when one exists, that it did not run and why, so the omission is never invisible. In an orchestrated run, a source commit the orchestrator itself makes after the last phase gets the `phase-verifier` verdict before it is pushed, per `/implementation:implement-dispatch` "Phase boundaries"
6. **Completion reply**. Say what now exists and repeat each `language idioms:` line Step 2 printed or a dispatched worker returned. Then give two separately labeled parts. **Choices made**: each call the plan or task left to you, which way you went and why. **Open decisions**, last: every decision still the user's, each with your recommendation, or `No open decisions.` when none remain. Keep the parts apart: a call you made and built on goes under Choices made, never Open decisions

## Skill chaining during execution

| Condition | Action |
|-----------|--------|
| Before writing first test | Invoke `/tdd:principles` (if enabled) via Skill tool for test design guidance |
| After each logical block | Invoke `/toolchain:check` (if enabled) via Skill tool; otherwise the project's own build |
| At every phase boundary | A `Review:`-tagged phase first gets its Step 4 phase-boundary review; then run the Step 4 ritual (plan marks + status + commit, then route the continuation last; a handoff entry with its resume prompt only on Step 4's own stop conditions or when the router routes there) |
| Worker-routed phase or autonomous orchestration | Invoke `/implementation:implement-dispatch` via Skill tool |
| Divergence detected (major) | Route back to the planning skill (invoke `/planning:plan review` (if enabled) via the Skill tool) |
| Technical question mid-implementation | Invoke `/discovery:research` (if enabled) via the Skill tool, otherwise disciplined multi-source research |
| Block adds or changes code that runs at runtime | Read [`${CLAUDE_PLUGIN_ROOT}/reference/observability.md`](${CLAUDE_PLUGIN_ROOT}/reference/observability.md) before writing it |
| Affected tests green at completion, change committed | Invoke `/mutation-testing:audit --persist-findings` (if enabled) via the Skill tool; report its result and continue whatever the score (Step 5) |
| All implementation complete, tests pass | Hand off to the pre-PR sequence in its own order. The Test-stage checks the change still needs (see Next), then review, then outcome verification once the diff is final, then the PR: `/review:quality-gate` (if enabled), then `/verification:confirm` (if enabled), with the PLAN.md path as its argument when a plan exists, then `/source-control:pull-request` (if enabled). Each invoked via the Skill tool, each when its plugin is enabled |

## What This Skill Does Not Do

- **Does not replace Claude's coding ability**. Provides execution discipline, not implementation instructions
- **Does not auto-execute plans**. Guides execution with checkpoints and validation. Code changes are still judgment calls
- **Does not replace `/verification:confirm` (if enabled)**. The `verification` plugin's outcome-verification skill (a separate plugin, when enabled) does comprehensive build + test + lint + outcome verification. This skill does incremental validation during implementation
- **Does not produce plans**. A planning pass does. If the plan needs revision, this skill routes back to it
- **Does not replace `/toolchain:check` (if enabled)**. The `toolchain` plugin's check skill (a separate plugin, when enabled) is the SSOT for build commands; this skill invokes it at the right moments and falls back to the project's own build command when that plugin is not enabled
- **Does not orchestrate workers**. `/implementation:implement-dispatch` owns the orchestrated dispatch cadence for worker-routed phases and autonomous runs. This skill detects the routing and chains to it

## Next

- Coverage of the change not yet planned: `/testing:plan`.
- Tests written during the work, their quality unchecked: `/testing:audit`.
- Survivors persisted by the advisory mutation run: `/testing:write`.
- A runtime-affecting change (UI, API, service, hook, script): `/testing:run-e2e`.
- Tests planned, checked and green: `/review:quality-gate`.

## Related

- Orchestrated worker-subagent execution: /implementation:implement-dispatch.
- Major divergence requiring replan: /planning:plan.
- Build and test checks during blocks: /toolchain:check.
- TDD test design guidance: /tdd:principles.
- Outcome verification after review: /verification:confirm.

## Gotchas

Every observed failure pattern for this skill is in [context/gotchas.md](context/gotchas.md). Read it before the first edit of an implementation session, and again at any stall point: a second workaround, a build error you are about to defer, a commit about to mix concerns. When a new pattern bites, record it in the topic's memory slice (`<memory_dir>/<slug>/`) as one lesson per file with a one-line summary at the top, in the same what-happens / why-it-is-bad / how-to-avoid shape, and consult that slice at the start of later sessions on the same topic. Do not edit the plugin's own file from a consuming project; maintainers fold patterns that recur across projects into it.
