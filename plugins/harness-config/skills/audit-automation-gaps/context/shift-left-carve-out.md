# audit-automation-gaps: shift-left carve-out to Already enforced

A candidate that deliberately duplicates a check a higher rung already runs, at edit time, is not
rejected by **Already enforced** alone. Duplication earns a hearing only when all three conjuncts
below hold, each stated with its evidence. Any conjunct that cannot produce its evidence fails, and
the candidate returns to REJECT. The carve-out changes which gate decides, never the REJECT-by-
default posture: a candidate that clears all three is handed to **Too slow** and the remaining
gates, not passed.

1. **Sampled frequency, never incident history.** The concern clears **Zero incidents** and
   **YAGNI** on a count sampled from the current tree, not from `git log`. A check the higher rung
   already runs suppresses its own incidents, so zero incidents in history is evidence about the
   incumbent check, not about the concern. Sample instead: run the check over a stated N of files
   or of recent edits and report hits over that N. Falsified when the sampled hit rate is under
   5 percent, which is the **YAGNI** threshold read against the sampled denominator. State N and
   the hit count, so the arithmetic is checkable rather than asserted.
2. **Placed where the check-placement rubric puts it.** A report-only duplicate (one that only
   prints findings) goes in a git `pre-commit` hook that blocks the commit on findings in changed
   lines, or the pre-PR check when its measured run is over the commit budget, never in
   a per-edit `PostToolUse` hook; a formatter duplicate may also rewrite once per batch from
   `PostToolBatch`, sending the model nothing. CI keeps re-running the check on the change.
   Falsified by a per-edit hook that sends findings to the model, a Claude Code hook that blocks a
   tool call to enforce a report-only check, or documentation presenting the local hook as a
   replacement for the CI check. The rubric is this marketplace's house rule, not upstream
   guidance: [check-placement](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/check-placement/README.md#the-rubric).
3. **Fits the remaining budget, as a hard gate.** Resolve the budget through the two-rung ladder in
   [context/hook-timing.md](hook-timing.md), then report four things: the measurement, the
   budget row judged against, which rung supplied it, and the headroom arithmetic. Falsified when
   the measured cost exceeds the stated headroom. Where the consuming repository documents a budget
   and its own accounting records no headroom on that row, the verdict is REJECT at **Too slow**
   whatever conjuncts 1 and 2 returned; the carve-out does not reopen a budget the consumer says is
   already overspent.

Why the carve-out is scoped this narrowly: the one reason we accept for duplicating a check into a
hook is that the hook then runs it for every author, whatever the model would have chosen. No
latency or placement argument may be offered as an upstream one, because no official page
addresses whether a check belongs in CI or in a hook.

- **Pointer**: when weighing what a hook guarantees that an instruction does not, fetch the opening
  of [Automate actions with hooks](https://code.claude.com/docs/en/hooks-guide) live.
- **Pointer**: when an argument for placing a check in a hook or in CI is offered as upstream
  guidance, read the absence record in [context/hook-timing.md](hook-timing.md)
  "Upstream-fact records".

These gates answer *should* we mechanize. Whether a candidate *can* be, and how far up the hierarchy
it climbs, is a separate enforceability question: the **Not scriptable** gate maps to concerns no
hook type reaches, **Already enforced** to a deterministic finding already escalated. `prompt` and
`agent` hooks do evaluate reasoning-only concerns.

- **Pointer**: before proposing a `prompt` or `agent` hook, fetch its status and fields live at
  [hooks: prompt and agent hook fields](https://code.claude.com/docs/en/hooks#prompt-and-agent-hook-fields).

Produce a verdict per candidate:

- **PASS**: clears all gates, provides genuine value
- **CONDITIONAL**: value exists but only under specific conditions (document the condition)
- **REJECT**: fails one or more gates (cite which gates and evidence)
