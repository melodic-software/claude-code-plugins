# Loop-lane profile: melodic-software/claude-code-plugins

Filled variable values and launch guide for the templates in [`loop-lane-prompts.md`](loop-lane-prompts.md). Holds no duplicated prompt blocks so template edits propagate without re-rendering.

## Contents

- [Variable values](#variable-values)
- [Reference spokes](#reference-spokes)
- [Launching](#launching)
  - [Worker lane](#worker-lane)
  - [Merge lane](#merge-lane)
  - [Attended queue, desktop-host](#attended-queue-desktop-host)
  - [Parked-decision burn-down, desktop-host, after the queue drains](#parked-decision-burn-down-desktop-host-after-the-queue-drains)

## Variable values

Filled instance as of 2026-12-21:

| Variable | Value |
| --- | --- |
| `{{REPO}}` | `melodic-software/claude-code-plugins` |
| `{{TIER}}` | `autopilot` |
| `{{STOP}}` | `--drain` |
| `{{MERGE}}` | `--merge human-only` (see [Merge lane](#merge-lane)) |
| `{{SHARD}}` | one of three predicates, see [Attended queue](#attended-queue-desktop-host) |
| `{{STARTED_AT}}` | the launch time, from `date -u +%Y-%m-%dT%H:%M:%SZ` |
| `{{DEADLINE_AT}}` | `unbounded` |
| `{{BUDGET_MINUTES}}` | `unbounded` |
| `{{MAX_TURNS}}` | `unbounded` |

For a bounded run, set `{{DEADLINE_AT}}` to the launch time plus `{{BUDGET_MINUTES}}`, and `{{MAX_TURNS}}` only to a ceiling the launch command enforces.

## Reference spokes

- Merge rung baseline, the work-class and provenance labels, and telemetry sinks: [`profile-claude-code-plugins-surfaces.md`](profile-claude-code-plugins-surfaces.md).
- Why `autopilot` does not raise the tracked `c2-mechanical` rung, why `--merge c3-this-run` stays unused, and why `{{MERGE}}` stays `--merge human-only`: [`profile-claude-code-plugins-rungs.md`](profile-claude-code-plugins-rungs.md).

## Launching

Run one worker lane and one merge lane on separate non-attended machines; fill each template block from the table above.

### Worker lane

Launch from a repo checkout with [1. Worker lane](loop-lane-prompts.md#1-worker-lane), filling `{{REPO}}`, `{{STARTED_AT}}`, `{{DEADLINE_AT}}`, `{{BUDGET_MINUTES}}` and `{{MAX_TURNS}}`.

### Merge lane

Fill [2. Merge lane](loop-lane-prompts.md#2-merge-lane) with `{{REPO}}`, `{{TIER}}`, `{{STOP}}`, `{{MERGE}}`, `{{STARTED_AT}}`, `{{DEADLINE_AT}}`, `{{BUDGET_MINUTES}}` and `{{MAX_TURNS}}` (renders line 1 as `/loop /source-control:babysit-loop melodic-software/claude-code-plugins autopilot --drain --merge human-only`).

Keep `--merge human-only` until telemetry meets the babysit-loop promotion-evidence predicate ([`profile-claude-code-plugins-rungs.md`](profile-claude-code-plugins-rungs.md#merge-override)).

### Attended queue, desktop-host

Fill [3. Attended queue](loop-lane-prompts.md#3-attended-queue) with `{{REPO}}` and one non-overlapping `{{SHARD}}` per terminal (each in its own worktree, never sharing a directory):

- `[escalated]`
- `[intake] where item number is even`
- `[intake] where item number is odd`

No fourth floater: overlapping buckets cause two terminals to mutate the same row.

### Parked-decision burn-down, desktop-host, after the queue drains

Fill [3b](loop-lane-prompts.md#3b-parked-decision-burn-down-attended-on-demand) with `{{REPO}}` (same checkout as the attended queue, or its own worktree standalone).
