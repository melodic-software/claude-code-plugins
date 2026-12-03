# Concurrent workers on one repository

## Concurrent workers on one repository

Two worker lanes can run on one repository. Each launch line passes its own
`--shard`, `--ordering`, and `--instance`, plus a stop mode (`--standing` or
`--drain`), without which a headless launch stops. Flag grammar and validation live in
[`invocation-argv.md`](../../plugins/work-items/skills/work-loop/reference/invocation-argv.md).

Lane A keeps issue numbers where `number % 2 == 0` and fills cap slots oldest first:

```text
/loop /work-items:work-loop --standing --shard 0/2 --ordering oldest-first --instance worker-a
```

Lane B keeps issue numbers where `number % 2 == 1` and fills cap slots newest first:

```text
/loop /work-items:work-loop --standing --shard 1/2 --ordering newest-first --instance worker-b
```

`--shard <i>/<n>` keeps items whose issue number satisfies `number % n == i`
(`invocation-argv.md`, `--shard`). `--ordering` orders the cap slots filled
from that shard (`invocation-argv.md`, `--ordering`). Two lanes that pass the
same shard select the same items.

**Each lane needs a distinct `--instance`.** Durable state is one telemetry
comment per instance
([Instance-collision check](../../plugins/work-items/skills/work-loop/reference/telemetry-upsert.md), "Instance-collision check (cycle start, before any write)").
A second live lane that resolves the same instance id writes nothing and stops.
With distinct ids, `item_cap`, `clean_streak`, `no_progress_streak`, and
`rate_limit_latch` stay on the instance that wrote
them
([`/work-items:work-loop`](../../plugins/work-items/skills/work-loop/SKILL.md),
"Telemetry and durable loop state").

**Both lanes share one subscription's rate-limit windows.** Each lane reads the
same rate-limits floor
([`/work-items:work-loop`](../../plugins/work-items/skills/work-loop/SKILL.md), "Rate-limits floor (inlined)").
A pause recorded there applies to every lane that is running.

Each lane is its own session, so the per-session subagent cap applies inside
that session
([Concurrent subagent limit](https://code.claude.com/docs/en/sub-agents#concurrent-subagent-limit);
**as of** 2026-10-03, **recheck** when that section changes the default or the
variable that sets it).

---
