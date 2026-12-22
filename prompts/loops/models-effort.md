# Models and effort pins: effort

- **Claim:** decline `/advisor` in unattended lane prompts, including the
  headless text form.
- **Basis:** <https://code.claude.com/docs/en/advisor#use-the-/advisor-command>.
  The text form sets or clears the advisor where there is no picker, and Fable
  as advisor can require one-time usage-credit consent the lane cannot give.
- **As of:** 2026-10-11.
- **Recheck:** the advisor page stops offering a text form, or a lane launch
  grows an attended step that can accept Fable usage-credit consent.

Launch every lane with an explicit `--effort`, chosen by matching the lane's
work against each level's "When to use it" text in
[Claude Code model config, "Choose an effort level"](https://code.claude.com/docs/en/model-config#choose-an-effort-level)
and verifying against the lane eval suites (`#21381`).
The attended queue renders interactive decisions where verification matters and
pins `high`. The worker lane and merge lane pin `medium` explicitly, so they do
not follow a later change to the launching model's default level: although the
worker lane renders a fail-closed admission verdict, on the `work-loop` eval
suite (`wl-*`, `claude-opus-5-6` / `2.1.354`, 4 cases × 3 runs, CI runs
`50929349171` vs `50929357993`,
[#21381](https://github.com/melodic-software/claude-code-plugins/issues/21381#issuecomment-7931196277)),
`medium` matched `high` on pass rate (9/12 = 75.0%) and mean score (0.792) at
-22.1% cost and -19.9% wall time (354s vs 442s),
recorded as a measured exception overriding the default verdict-lane rule in
`docs/plugin-philosophy.md`, while the merge lane's root coordinates and
partitions rungs for workers. Code and verification work never runs below
`medium`.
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

**As of:** 2026-12-21 (`claude-opus-5-6` / `2.1.354`). **Recheck trigger:** the "Choose an effort level"
section is renamed or its rows change, the "Adjust effort level" section
changes the resolution order, the fallback or the caps, the default effort
of a model a lane launches on changes, or the `work-loop` suite's cases or the
worker lane's model change.
