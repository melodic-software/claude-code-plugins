# Consumers and launch surfaces: table

| Consumer | Plugin | Lane |
|---|---|---|
| `work-loop` | `work-items` | worker (PR-authoring drain) |
| `attend-queue` | `work-items` | attended triage / escalation queue |
| `babysit-loop` | `source-control` | merge lane over `/source-control:babysit-prs` |

**Launch surfaces.** A lane launches interactively via `/loop`, the primary surface because it
ships with Claude Code and so is present wherever `lanes` is not (Pointer: for what ships bundled,
see [Bundled skills](https://code.claude.com/docs/en/skills#bundled-skills)),
or headless via the `harness-ops` `lanes` launcher, which stores the one-line lane prompt through its `prompt_dir` interface (#480). `lanes` is a **supporting, strictly one-directional**
launcher: it launches the lane; no lane body ever requires, imports, or degrades without
`harness-ops`. Every mention of `lanes` in a lane body is presence-gated with the `/loop` fallback
documented at the site, per the [seam-phrasing convention](../seam-phrasing/README.md).

**Two launch shapes, selected per invocation, and neither deprecates the other.** Supplying an interval
(`/loop 15m …`) gives the fixed-interval shape, a cron schedule; omitting it gives the self-paced shape, with
each delay inside [invariants-pacing.md](invariants-pacing.md)'s bounds. We treat `ScheduleWakeup` as the pacing mechanism of
the self-paced shape only. The [invariants-pacing.md](invariants-pacing.md) `/loop` expiry (30 days for a loop created on 2.1.330 or later, 7
days for an older one) binds both shapes. Both are current; this note reconciles which applies
where and changes neither. Pointer: for both shapes, see
[Run on a fixed interval](https://code.claude.com/docs/en/scheduled-tasks#run-on-a-fixed-interval)
and
[Let Claude choose the interval](https://code.claude.com/docs/en/scheduled-tasks#let-claude-choose-the-interval);
for when each fixed-interval run starts, see
[Jitter](https://code.claude.com/docs/en/scheduled-tasks#jitter).

- **A lane always omits the interval.** Two [invariants-pacing.md](invariants-pacing.md) invariants need the self-paced shape and neither
  survives a cron schedule. *Idle backoff*, the standing shape's "idle backs off toward longer
  wakeups", derives the next delay from what the cycle just observed, which a fixed cadence cannot
  consume. And a self-paced loop can **end itself** (Claude calls `ScheduleWakeup` with
  `stop: true`), which is how the drain shape's terminal state stops a lane cleanly; a drain lane
  launched with an interval lacks that stop, so its terminal state cannot end it
  (Pointer: for how each shape stops, see
  [Stop a loop](https://code.claude.com/docs/en/scheduled-tasks#stop-a-loop)).
  The lane shape
  is therefore self-paced because those two invariants require it. Two of the lane's other per-cycle signals,
  the adaptive-cap streak and seam exit 8 counted as dirty, govern *how much work a cycle takes
  on*, not when the next one fires, and are unaffected by either shape. The drain-exit snapshot is
  not one of them. It is the pacing signal named above, the input deciding whether the cycle calls
  `ScheduleWakeup` with `stop: true` instead of scheduling another run at all.
- **A fixed interval is the operator's shape for invoking a single-pass mechanic directly.** The
  interval chosen once *is* the whole cadence policy. No per-cycle state derives a better one, so
  there is nothing for the cron schedule to discard. `babysit-prs`'s documented
  `/loop 15m /source-control:babysit-prs worker --unattended` line is that shape.

The two shapes coexist inside one plugin without conflicting because they answer different
invocations, not competing defaults: `babysit-prs` documents a fixed-interval launch of *itself*,
while its cadence mapping (the self-pacing cadence contract owned by the
`source-control:babysit-prs` skill) is the self-paced contract the `babysit-loop` lane consumes.
Reading either as the other's default is the confusion this note exists to prevent.
