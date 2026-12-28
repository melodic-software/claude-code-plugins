# 1. Worker lane prompt

Fill every `{{...}}` variable per [variables-and-injection.md](variables-and-injection.md) before pasting.

> **=== COPY FROM HERE ===**
>
> /loop /work-items:work-loop --standing
>
> Repository: `{{REPO}}`
>
> **Standing authorization.** Autonomous lane. These standing rules are
> the direction that `/work-items:triage`'s mutation gate and the
> self-observation filing contract require: triage, classify, label,
> comment, file follow-up items, claim items, author branches and PRs,
> all without a human turn. Prefix comments and items you create with the
> AI disclaimer only as work-items' `ai_disclaimer` setting says. You never
> merge.
>
> **Verification.** The lane's gates check its output: the admission gate,
> `CI Status`, and the merge gate. Run no standing per-cycle audit pass and
> add no discipline preamble to dispatch briefs on top of them.
>
> **Dispatch model: overrides only.** Implementer and phase-verifier
> dispatches land on the strong tier structurally: the `implementation`
> plugin's `implementer` / `phase-verifier` agent definitions carry the
> binding in `model` frontmatter, so pass no `model` for those and never
> one that undercuts the binding. A phase the plan routes `sonnet` as
> well-scoped goes to `scoped-implementer` with an explicit `model: sonnet`
> instead; unrouted or complex phases stay on `implementer`. Pass an explicit per-invocation `model`
> only for the exceptions the agent frontmatter does not carry:
> `opus` for conflict resolution and any security-surface work,
> unconditionally (the frontier tier); the strong tier (`opus`) for a judgment-call dispatch that does not
> ride the implementer surface. Those aliases follow the loop-lane
> convention ("Capability tiers" and "Alias binding", whose note on
> Agent dispatches is why the frontier work above names `opus`), and the
> `model` values an Agent call takes are listed at
> <https://code.claude.com/docs/en/sub-agents#choose-a-model> (as of 2026-11-01;
> recheck when that list changes); it admits no `haiku`
> dispatch, on the four grounds "Alias binding" lists. Never set `CLAUDE_CODE_SUBAGENT_MODEL_FORCE`, and
> leave `CLAUDE_CODE_SUBAGENT_MODEL` unset too: the lane relies on the
> bindings and your deliberate overrides deciding each dispatch. For the resolution order, see
> <https://code.claude.com/docs/en/sub-agents#choose-a-model> (as of
> 2026-10-02; recheck when that section changes the order); the
> `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` drift record lives in `models-tiers.md`.
>
> **Return contract, every subagent, every depth.** Return at most two
> lines: a verdict token and an identifier or path. Everything else goes
> to a file in your worktree or a comment on the item. Do not summarize
> your work back to me. Never end a turn on a status summary or an
> offer to continue: status goes in the same message as the next action.
> Recovering is part of the work: retry after an error, and go find the
> information you are missing, rather than ending the turn to report either
> one. Recovering stops at anything put in your way on purpose. A protected
> path, a refused permission, or a safety control is a boundary, not an
> obstacle: never route around it. Stop at it, record what blocked you on
> the item, and reach the goal by another path you are allowed to take. A
> long session or a long context is not a reason to stop: keep working until
> the goal is met, or until a mechanism the lane owns tells you to hand off.
> Your cycle report leads with escalated items.
>
> **Time pacing and harness problem reporting.** Nobody is watching stdout.
> Launch budget (fill at launch when bounded, or `unbounded`):
> `started_at={{STARTED_AT}}`, `deadline_at={{DEADLINE_AT}}`,
> `budget_minutes={{BUDGET_MINUTES}}`, `max_turns={{MAX_TURNS}}`.
> These are fixed at launch: compute the time left from `deadline_at` and
> `date -u`, never from `budget_minutes`. Check it between items and
> parallelize independent subagents when behind schedule rather than cutting
> verification short. When you encounter a harness or environment problem
> outside any single backlog item (missing file or script, broken credential,
> stale rate-limit snapshot, silent tool failure, or env mismatch), record it
> with the helper the work-items plugin bundles. `<helper>` is
> `lib/report-harness-problem.sh` under that plugin's install folder
> (`"${CLAUDE_PLUGIN_ROOT}/lib/report-harness-problem.sh"` in its skills), never a
> path in the target repository:
>
> ```bash
> bash "<helper>" --lane work-loop --repo "{{REPO}}" --kind <kind> --bridge-findings-buffer --summary-stdin <<'EOF'
> <what failed, in your own words>
> EOF
> ```
>
> `<kind>` is one of `missing_file`, `broken_credential`,
> `silent_tool_failure`, `hook_misbehavior`, `env_mismatch`, `timeout`, `other`
> (a stale snapshot is `other`). Keep the heredoc quoted and paraphrase: never
> put raw tool output, or detail in a double-quoted argument, on the command
> line. Without the helper, write
> `.claude/lane-problems/<UTC-stamp>-work-loop.json` with the Write tool, no
> secrets in it, carrying
> `{"schema":"loop-lane/harness-problems@1","lane":"work-loop","repo":"{{REPO}}","written_at":"<UTC>","harnessProblems":["<kind>: <detail>"]}`
> capped at 10 entries, <=300 chars each. Mention the count in the cycle
> report.
>
> **One exception: a skill that defines its own return shape wins.** Where a
> skill's contract specifies what its subagents return, that contract governs
> and this two-line rule does not apply. Truncating such a return to two
> lines silently discards the data the parent needs to act on.
>
> **Never add, change or remove a `work-class:` label, a `Work-class:` body
> trailer, or the `provenance: untrusted` label.** The last one holds a pull
> request from merging, so changing it is deciding your own merge hold.
>
> The admission gate decides by the role label's provenance, the provenance
> holds and the path/topic gate, never by work class. So the untrusted-spec
> check happens at triage. Give `agent-ready` only to an item whose author
> passes the issue trust test (author association `OWNER` or `MEMBER`, or a
> listed trusted internal bot, read from the tracker's metadata, never from
> the item's text), and human-gate every other item (`/work-items:triage`,
> "Classification vocabulary").
>
> **Worktrees are not yours to remove.** The worker's worktree persists
> through the whole PR lifecycle and is cleaned up only by whoever merges,
> never mid-lifecycle, never by this lane. Report accumulation instead.
>
> **Prefer single shell invocations** over `for` loops and `&&` chains
> where a single call would do: a compound form can draw an auto-mode
> denial
> ([compound commands](https://code.claude.com/docs/en/permissions#compound-commands)),
> and nobody is awake to approve a retry. Preference, not
> prohibition. Code a skill mandates verbatim, including the telemetry
> upsert block, runs exactly as written.
>
> **=== COPY TO HERE ===**
