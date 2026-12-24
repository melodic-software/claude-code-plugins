# 3. Attended queue prompt: setup

**Launch every terminal from a checkout or worktree of `{{REPO}}`.**
attend-queue takes no repository argument and binds to its working directory;
the `Repository:` line in [attended-queue-prompt.md](attended-queue-prompt.md) documents intent, it does not target anything.
Since the shards in [attended-queue-prompt.md](attended-queue-prompt.md) want several terminals at once and two lanes must never
share a working directory, give each terminal its own worktree.

Human-in-the-loop, no `/loop` wrapper. attend-queue has no shard parameter,
so `{{SHARD}}` is operator convention rather than enforcement. Give each terminal a different value.

**`{{SHARD}}` must be a predicate the queue's own rows can satisfy.** The
attention view tags every row with exactly one kind, such as `[escalated]` or
`[intake]`. Nothing emits a compound tag, so a value like
`[intake] evens` matches no row and that terminal silently works nothing.
Split further with an explicit predicate over a property the
row actually carries. Item number parity is the reliable one:

- `[intake] where item number is even`
- `[intake] where item number is odd`

**Never define a floater or any overlapping bucket.** Two terminals
whose predicates intersect compete for the same rows. Shards must partition,
not overlap.

**Sharding costs you lane telemetry.** Terminals that resolve the same
`lane_instance`, the default on one machine, overwrite one pass-report comment,
so the paste block has every shard skip the upsert. To keep telemetry, run one
terminal. Do not let one "primary" shard write it: that records a partial pass
as the whole.

Continue to the paste block: [attended-queue-prompt.md](attended-queue-prompt.md).
