# Session mode, evidence bar, research gate

The bulk behind the short pointers in [`../SKILL.md`](../SKILL.md). Every entry here feeds the
existing pipeline; none adds a step.

## Contents

- [Entry rules](#entry-rules)
- [`session`](#session)
- [Evidence bar](#evidence-bar)
- [Research gate](#research-gate)

## Entry rules

- `session` runs only when the operator types it. No hook starts it, no schedule does, and the
  model never selects it. A model that judges a session worth the pass says so in one line and
  waits; it does not run the mode.
- It is a whole argument. Beside any other token, stop and name the accepted set
  (`<plugin>[:<component>]`, `session`); never guess which one was meant.
- `arm` is not an argument: the session-flow observer needs no arming. Say it runs by itself
  when session-flow's `observer_enabled` is on, launch nothing, and stop.
- Nothing here changes step 6. An unattended `session` run falls to rung 4 like any other
  unattended run.

## `session`

Run at session end, over what the session used.

1. **Find the ledger.** Session-flow's running-retro ledger is a documented artifact: the file
   in the running-retro ledger directory (default `.work/running-retros/`) matching
   `*-running-retro-*.md` whose frontmatter `session_id` is this session. `/session-flow:running-retro`
   not available: say the session-usage capability is missing and stop; the operator can still run
   `/plugin-quality:audit <plugin>:<component>` by name.
2. **Read `plugin_usage`.** The ledger's frontmatter key `plugin_usage` is one line of JSON:
   `skills` maps `<plugin>:<skill>` to an invocation count, from the model's Skill tool calls and
   the operator's typed `/<plugin>:<skill>` commands, as of the last checkpoint. Discovery is by
   skill invocations only, because `plugin_usage` counts skills and attributes no hook run to a
   plugin. No ledger, or no such key: tell the operator to run
   `/session-flow:running-retro` and re-run this mode, name the by-name form above, and stop, with
   no second parser: no count over the transcript by any tool. With
   session-flow's `observer_enabled` on, live checks write the ledger during the session but do
   not stamp `plugin_usage`, and a later session start's catch-up stamps it only for a session
   that got no live checks, so inside the live session the key comes from a checkpoint.
3. **Build the list.** One row per used skill (`<plugin>:<skill>`, count), ordered by count. Drop
   this audit's own row unless the operator adds it back. A plugin whose hooks ran but whose
   skills did not is added by hand at the confirm step.
4. **Confirm.** Show the list and wait: the operator removes rows, adds targets by hand, or
   accepts. An empty confirmed list ends the run with "nothing to audit". The list is never
   applied unconfirmed while an operator is present.
5. **Feed the pipeline.** The confirmed list is the resolved target list of the SKILL's Target
   resolution: one packet per target, steps 1 to 3 per target, steps 4 to 6 once over the union.
   Add the ledger to each target's step-1 evidence as a source of transcript excerpts. The audit
   never waits for a ledger and never fabricates one.

Unattended, the discovered list stands as the confirmed list. Record it in `evidence.md` as
auto-resolved with its source (the ledger), the same treatment step 4 gives a safe default.

## Evidence bar

A candidate finding is fileable only when a session artifact backs it: a report the component
printed, an exit code, or a transcript excerpt, saved in the packet and cited by file. A
reproduction the auditor ran and saved counts (its output and exit code are the artifact). These
do not count alone: a doc citation, the auditor's reading of the source, an opinion, a
recollection of what happened.

A candidate without one is **unfiled**. Record it in `contract.md` under `## Unfiled`, one row per
candidate: the candidate, the reason no artifact backs it, and the artifact that would qualify it.
Tell the operator in the step 3 presentation. An unfiled candidate is never emitted, in any sink,
at any confidence. It re-enters step 3 only when an artifact is obtained (for example a reproduction
run in this session) and saved to the packet.

## Research gate

Every load-bearing claim in the item carries a `research:` line in the ledger
(`reference/categories.md`); a claim without a checked tier record is stated as an open question.
A suggested change (a remediation the item proposes, as opposed to a defect it reports) also
carries a readiness label, decided at step 4:

1. When the finding holds no `tier-0` or `tier-1` record whose sources support the change, run
   `/discovery:research` on the change when the discovery plugin is enabled: the question is
   whether current authoritative sources support the change.
2. Record the result in the item under `## Research`: each source with its tier as the `auditor` or
   the research pass recorded it, its URL, the fetch date, and whether it supports or dissents. Do not restate
   the tier definitions; the research skill owns them.
3. Only a change with that section filled from a record `collect-categories.sh` passed gets
   `agent-ready`. Every other change gets `needs-decision`. Research absent, declined, or empty means
   `needs-decision`. The audit never
   assigns `agent-ready` on its own judgment.

The two names are roles, not literal labels. Read each from the target repository's tracker
binding, `config.role_labels` under `tracker:` in its `docs/conventions/work-items.yaml`:
`agent-ready` is the `autonomous-eligible` role and
`needs-decision` the `owner-decision` role. With no binding or no entry for a role, use its
default: `agent-ready` and `needs-owner-decision`, unless the repository declares others. Where the sink has no labels, keep the rule
and state the decision in the item.
