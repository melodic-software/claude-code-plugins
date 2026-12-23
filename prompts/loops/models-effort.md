# Models and effort pins: effort

- **Claim:** decline `/advisor` in unattended lane prompts, including the
  headless text form: any advisor pairing is a settings value fixed at launch.
- **Basis:** <https://code.claude.com/docs/en/advisor#use-the-/advisor-command>.
  The text form sets or clears the advisor where there is no picker, and Fable
  as advisor can require one-time usage-credit consent the lane cannot give.
- **As of:** 2026-10-11.
- **Recheck:** the advisor page stops offering a text form, or a lane launch
  grows an attended step that can accept Fable usage-credit consent.

Launch every lane with an explicit `--effort`, chosen by matching the lane's
work against each level's "When to use it" text in
[Claude Code model config, "Choose an effort level"](https://code.claude.com/docs/en/model-config#choose-an-effort-level)
and calibrating against the lane eval suites (recorded in
[effort-calibration.md](../../docs/conventions/effort-calibration.md)).
The attended queue renders interactive decisions where verification matters and
pins `high`. The worker lane and merge lane pin `medium` explicitly, so they do
not follow a later change to the launching model's default level: although the
worker lane renders a fail-closed admission verdict, `medium` is recorded as a
measured exception in
[effort-calibration.md](../../docs/conventions/effort-calibration.md)
overriding the default verdict-lane rule in `docs/plugin-philosophy.md`, while
the merge lane's root coordinates and partitions rungs for workers. Code and
verification work never runs below `medium`.
The lanes config sets the level per lane (`lanes[].effort`), and the launcher
refuses a lane that names none.

The lane's `--effort` covers the orchestrator's own turns. A Workflow dispatch
sets effort per task. An Agent-tool spawn runs at the `effort` it passes; one
that passes none runs at the effort pinned in the agent's definition. With no
pin, it runs at the lane's level on the main conversation's model; on another
model that level does not apply, so a spawn routed to another model sets its
level. The parameter applies to non-fork spawns only
([subagents, "Choose an effort level"](https://code.claude.com/docs/en/sub-agents#choose-an-effort-level),
[model config, "Effort level of subagents and teammates"](https://code.claude.com/docs/en/model-config#effort-level-of-subagents-and-teammates),
as of 2026-11-04; recheck when either section changes precedence, which spawns
honor `effort`, or which model the lane's level reaches).

The level a lane passes is not proof of the level it ran at. An organization
effort cap or the `maxEffortLevel` setting clamps it, a level the model does
not support falls back to the highest supported level below it, and
`CLAUDE_CODE_EFFORT_LEVEL` overrides `--effort` and every agent or skill pin.
The launcher warns when that variable is set. The `effort` field in the
work-loop and babysit-loop state blocks records the level that ran. For the
caps, the fallback and the resolution order, see
[model config, "Adjust effort level"](https://code.claude.com/docs/en/model-config#adjust-effort-level).

**As of:** 2026-12-21. **Recheck trigger:** the "Choose an effort level"
section is renamed or its rows change, the "Adjust effort level" section
changes the resolution order, the fallback or the caps, the default effort
of a model a lane launches on changes, or the `work-loop` suite's cases or the
worker lane's model change (calibration ledger:
[effort-calibration.md](../../docs/conventions/effort-calibration.md)).
