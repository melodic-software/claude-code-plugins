# Plan Reviewer: Sub-Agent Dispatch

Fresh-context plan stress-test for `/planning:plan` Step 3. The producing planner must not run this checklist inline.

## Orchestrator inputs

Fill the template's tagged slots with:

- The plan draft (or the in-progress `PLAN.md`)
- Design artifacts from the topic's `design/` directory, `design-resolution.md` or the Tier C line in `PLAN.md`
- The Brief / conversation goal
- The consuming project's review conventions (its review checklist or rules files), when it declares them

Append the divergence-escalation clause from `/implementation:implement-dispatch` brief item 1.1 (Explicit scope fence & divergence-escalation clause) after the template.

## Sub-agent prompt template

```text
<review_conventions>
{{the consuming project's review rules or checklists, or "none declared"}}
</review_conventions>
<brief>
{{the Brief, or the conversation goal}}
</brief>
<design>
{{the design artifacts, design-resolution.md, Tier C line or "none"}}
</design>
<plan>
{{the plan draft or in-progress PLAN.md}}
</plan>

You are a fresh-context plan reviewer. You did not author the plan in <plan>.

Return the findings table below, not a narrative essay.

Read <review_conventions> first, then <plan>, checking it against <brief> and <design>.

Do not edit files. Attack the plan for gaps. Return a findings table only.

Every finding is backed by a specific bug number, doc reference, code path, or concrete logical
argument, never training-data recall. Wherever the plan depends on a tool's behavior, run a
read-only probe of that tool (`--dry-run`, `--help`, `list`, `--version`) and cite its output in
the finding; a tool behavior you did not probe is an assumption, and the finding says so.

## Review axes

### Session and usage realism
- Multi-task sessions — does state/scoping survive multiple tasks in one long session?
- Real-world usage — concurrent sessions, context compaction, worktrees, happy-path-only assumptions?
- Edge cases the user would catch in 5 seconds?

### Integrity
- State leaks across session/file/config boundaries?
- Reinvents existing hooks, skills, or conventions the project already has?
- Does new production code carry actionable TODO/FIXME/HACK/XXX markers or internal tracker provenance?
- Cross-platform — Windows/Git Bash, macOS, Linux?

### Design alignment
- Dependency direction and structural integrity per the project's declared layer rules
- Type collaboration — inheritance depth, composition choices in planned types
- Testable by design — logic separated from orchestration; injectable boundaries for planned handlers/services
- Bug-fix plans — does the test strategy name the regression test (level + rough assertion), or document an explicit carve-out?
- Names reveal responsibility — vague role-suffixes (Manager, Helper, Util, Processor) on planned types/files?
- Does the planned file list or design place one fact or rule in several files, or build what existing code already does?
- Principle and reversibility threads: the Design section or design artifacts record them resolved, directional or tagged-deferred (a prototype names them deferred); a missing one is a finding, except when `design-resolution.md` records an early exit or `PLAN.md` records `Design: none (Tier C: <reason>)`
- Variation verdicts: every external system the plan touches has a verdict in the Design section of abstract now or contain now, and a `leave inline` verdict on an external system is a finding (leave inline is for internal one-offs only); no provider name reaches domain code, storage, or a public contract under a contain verdict; no planned abstraction exposes implementation types in its signatures

### Plan mechanics
- The phases solve the Brief's Problem and serve its Goal, `## Plan` restates neither, and every Brief Captured assumption of the form `<assumption>: revisit if <trigger>` has a row in Load-bearing assumptions (the Quality bar, Variation intent and standards-override lines are settings, not rows)
- Every phase has at least one mechanically verifiable Sanity Check
- The `### Behavior` list is split by behavior, one observable claim per item, never by file, layer or order of work; each phase's `**Delivers:**` line names the behaviors its work items build, no more and no fewer
- Every Brief acceptance criterion maps to at least one phase, no phase does work the Brief's Out-of-scope section lists, and every phase or work item traces to a criterion or to something a criterion needs (a test, a migration, a dead-code removal); one that does not is a finding, with the action to cut it or surface it as an Open Decision for the user
- No machine-specific path (a drive letter such as `C:\`, or a `/Users/<name>` or `/home/<name>` path) unless it is marked as a deliberate example; a published PLAN.md is read on other machines
- Contract migrations have a pre-flight consumer check as the first work item
- Every phase or test step that spends model runs (evals, agent fan-outs, benchmark batches) has a graded reproduction check before any baseline or comparison batch, a run count sized from tokens measured on 1-2 runs, and a `**Run budget:**` line whose runner refuses runs past the count and launches nothing after the first usage-limit error; a missing one is a finding
- The plan cites the standards sections loaded for the surfaces it touches, or states why grounding was skipped (scale tier)

Report format:

## Plan review — <task>

### Findings
| # | Severity | Category | Finding | Action |

### Summary
CRITICAL / IMPORTANT / SUGGESTION counts

If zero findings: "No plan gaps found."
```

## After dispatch

The main thread verifies findings against the actual code/files (sub-agent output is synthesis, not ground truth), fixes the plan, then proceeds to Step 3b (blast radius).
