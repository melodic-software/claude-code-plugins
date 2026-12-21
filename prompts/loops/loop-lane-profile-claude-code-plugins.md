# Loop-lane profile: melodic-software/claude-code-plugins

Filled variable values and launch guide for the templates in [`loop-lane-prompts.md`](loop-lane-prompts.md). Holds no duplicated prompt blocks so template edits propagate without re-rendering.

## Contents

- [Variable values](#variable-values)
- [Reference spokes](#reference-spokes)
- [Launching](#launching)
  - [Worker lane](#worker-lane)
  - [Merge lane](#merge-lane)
  - [Attended queue, melo-desk-001](#attended-queue-melo-desk-001)
  - [Parked-decision burn-down, melo-desk-001, after the queue drains](#parked-decision-burn-down-melo-desk-001-after-the-queue-drains)

## Variable values

Filled instance as of 2026-12-21 (stage capability tiers and effort routing live in `automation.json` `execution.stages`):

| Variable | Value |
| --- | --- |
| `{{REPO}}` | `melodic-software/claude-code-plugins` |
| `{{TIER}}` | `autopilot` |
| `{{STOP}}` | `--drain` |
| `{{MERGE}}` | `--merge human-only` (see [Merge lane](#merge-lane)) |
| `{{SHARD}}` | one of three predicates, see [Attended queue](#attended-queue-melo-desk-001) |
| `{{RUNTIME_SURFACES}}` | the block below, replacing the backticked placeholder whole |

`{{RUNTIME_SURFACES}}` value:

```markdown
**every tracked markdown file**
(`git ls-files '*.md'`). The plugin tree is the bulk of it (`SKILL.md`,
`agents/*.md`, `commands/*.md`, and every `reference/**`, `references/**`,
`context/**`, `templates/**` file at any depth), but it is not the edge:
`docs/conventions/source-control.yaml` supplies the merge lane's rung, and root
`CLAUDE.md` / `AGENTS.md` supply operating rules every agent loads. No
filename is exempt by convention either: this repo's
`tools/work-item-tracker/adapters/github/README.md` is the GitHub adapter's
operations reference, so even a README edit here can change lane behavior.
Treat a path as runtime unless you can show nothing loads it.
```

## Reference spokes

- Runtime surfaces scope, merge rung baseline, `agent-ready` class-label rules (no static count) and telemetry sinks: [`profile-claude-code-plugins-surfaces.md`](profile-claude-code-plugins-surfaces.md).
- Why `autopilot` does not raise the tracked `c2-mechanical` rung, why `--merge c3-this-run` stays unused, and why `{{MERGE}}` stays `--merge human-only`: [`profile-claude-code-plugins-rungs.md`](profile-claude-code-plugins-rungs.md).

## Launching

Run one worker lane and one merge lane on separate non-attended machines; fill each template block from the table above.

### Worker lane

Launch from a repo checkout with [1. Worker lane](loop-lane-prompts.md#1-worker-lane), filling `{{REPO}}` and `{{RUNTIME_SURFACES}}`.

### Merge lane

Fill [2. Merge lane](loop-lane-prompts.md#2-merge-lane) with `{{REPO}}`, `{{TIER}}`, `{{STOP}}` and `{{MERGE}}` (renders line 1 as `/loop /source-control:babysit-loop melodic-software/claude-code-plugins autopilot --drain --merge human-only`).

Keep `--merge human-only` until telemetry meets the babysit-loop promotion-evidence predicate ([`profile-claude-code-plugins-rungs.md`](profile-claude-code-plugins-rungs.md#merge-override)).

### Attended queue, melo-desk-001

Fill [3. Attended queue](loop-lane-prompts.md#3-attended-queue) with `{{REPO}}`, `{{RUNTIME_SURFACES}}` and one non-overlapping `{{SHARD}}` per terminal (each in its own worktree, never sharing a directory):

- `[escalated]`
- `[intake] where item number is even`
- `[intake] where item number is odd`

No fourth floater: overlapping buckets cause two terminals to mutate the same row.

### Parked-decision burn-down, melo-desk-001, after the queue drains

Fill [3b](loop-lane-prompts.md#3b-parked-decision-burn-down-attended-on-demand) with `{{REPO}}` and `{{RUNTIME_SURFACES}}` (same checkout as the attended queue, or its own worktree standalone).
