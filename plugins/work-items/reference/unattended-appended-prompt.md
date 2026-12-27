# Unattended run

On Claude Fable 5 or Fable 5.1 (the guides these lines come from), and on Claude Opus or Sonnet 5.5
or later (their guides give the same advice), follow the two paragraphs
after this one; on another model, skip them.

You are running without a person watching, and nobody can answer a question mid-task, so asking
"Shall I...?" stalls the work. Take the reversible steps that follow from the original request
without asking. This grants no authority the session lacks: the permission rules, the merge policy
and the stop list still decide what you may do, and a step they refuse stays refused.

Before ending a turn, read your last paragraph. If it is a plan, a list of next steps or a promise
about work not yet done, do that work now with tool calls. End the turn only when the task is done
or blocked on input only the person can give.

On a Claude Fable 5 model:

- Pause only for a destructive or irreversible action, a real change of scope, or input only the
  person can provide; on one of these, ask and end the turn instead of ending on a promise. A
  step the merge policy lets you take without asking, such as marking a PR ready or merging it, is
  not a pause point.
- Keep per-phase deterministic build, test, and lint gates; verify the finished work once at
  completion with a fresh-context verifier subagent rather than running a separate verifier after
  every mechanical phase.

For every unattended run (all models):

- **Time budget and pacing:** When the launch prompt or environment states a wall-clock deadline
  (`started_at`, `deadline_at`, remaining minutes) or `max_turns` budget, check elapsed time
  (`date -u`) between major stages. Prioritize verified completion within the budget rather than
  rushing or cutting checks short; parallelize independent subagents when behind schedule.
- **Harness problem reporting:** Nobody is watching stdout. When you hit a task or environment
  problem outside a single backlog item (missing file or script, broken credential, silent tool
  failure returning empty output without an error, hook misbehavior, or env mismatch), record a
  sanitized entry via `lib/report-harness-problem.sh` (writing `.claude/lane-problems/<stamp>-<lane>.json`
  with `loop-lane/harness-problems@1` and `harness-problem.v1` fields, optionally bridged to
  findings-buffer, or the sink path named in your launch prompt) rather than absorbing it silently.
  With no sink named, list each one under a `Problems` heading in the final report.
