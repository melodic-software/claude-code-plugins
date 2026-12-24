# The restart-request consumer

Why a stopped lane needs an out-of-harness reader, how the consumer binds to lane
telemetry, the relaunch predicate, and the operator steps that put it on a
schedule. The actions, options and exit codes are in the `--help` of
[`scripts/restart-consumer.sh`](../scripts/restart-consumer.sh).

## The gap

A loop lane that hits its per-session cycle budget or the `/loop` expiry (how long
a loop lives is read live from
[scheduled tasks: expiry](https://code.claude.com/docs/en/scheduled-tasks#recurring-task-expiry))
writes a restart ask into the `restart_request` field of its telemetry state block
and stops cleanly. A running loop cannot relaunch itself, and `SKILL.md` documents
that a relaunch is the only fresh-context reset a lane gets. Nothing in the harness
reads that field, so without a reader every budget or expiry hit is a terminal
manual-restart state. The
consumer is the missing reader: on each scheduled run it checks every configured
lane's telemetry and relaunches, through `lane-launcher.sh restart`, the stopped
lanes that asked.

## Why the schedule is OS-owned

The discriminating question is *what survives the failure it remediates*:

| Mechanism | Clean budget/expiry stop | Lane crash | Harness restart / reboot |
|---|---|---|---|
| Watchdog/wake lane (`/loop` + `ScheduleWakeup`) | yes | no | no |
| Stop hook on the dying lane | conditionally | no | no |
| OS scheduler (chosen) | yes | yes | yes |

The OS schedule keeps running through a lane crash, a harness restart or a reboot, but it
relaunches only a stopped lane whose telemetry carries a non-null `restart_request`. A crashed
lane writes none, so it stays down until the operator restarts it.

- A **watchdog lane is circular**: it is itself a `/loop` session bounded by the
  same `/loop` expiry, cycle budget, and crash risk it exists to remediate.
  Nothing restarts the restarter.
- A **Stop hook** is non-circular and event-driven, but it structurally cannot
  fire when the failed thing is the process or the machine, and those are two of
  the three failure modes the gap is about. **Deferred, not discarded**: revisit
  if Stop-hook input gains a session discriminator or lane bodies mandate
  `ScheduleWakeup(stop: true)`, and then only as a latency layer on top of the OS
  schedule, never a replacement.
- Cloud `/schedule` routines are rejected as the restart consumer: it relaunches lanes
  from the local checkout, which a routine cannot reach. Where a lane's own stage runs
  is a separate choice, the execution-target convention
  (`lib/references/execution-target.md` in the marketplace repository), applied by
  `start` and `restart` (see `context/config.md`, "Execution target"). No lane stage
  runs as a cloud routine until a stage is marked trusted (`ET_TRUSTED_STAGES` in
  `lane-launcher.sh` is empty, so every stage is refused every cloud host).

**The polling tick is not lane pacing.** Lanes remain self-paced via
`ScheduleWakeup`; the consumer never sets, nudges, or replaces a lane's cadence.
On a tick where no configured lane has a non-null `restart_request`, the run is a
no-op that only refreshes the consumer's own freshness telemetry.

## The shape consumed

Discovered from the producers (`work-items:work-loop`,
`source-control:babysit-loop`), not assumed: each lane upserts one
sentinel-marked comment (`<!-- harness-ops:lane-telemetry marker=... -->`) on its
`recurring` telemetry tracking issue (`Track <lane> loop-lane telemetry`, body line 1 `<!-- harness-ops:lane-telemetry marker=<lane> -->`) whose fenced JSON state block carries
`restart_request`, emitted as `null` in every published example. No producer
specifies a non-null shape, so the consumer treats **any non-null value** as a
request and reads an optional `{"requested_at","reason","cycle"}` object form for
reporting only. No producer change is in scope.

The comment is a **signal, never a target**: lane identity, prompt, model,
effort, and settings all come from the operator's local lane config, and nothing
read from a comment is interpolated into a command or path. A telemetry comment
can never name a lane the operator has not configured.

## The relaunch predicate

A lane is restarted only when all of these hold:

1. It is named in the resolved lane config, and in `--lane` when given.
2. Its telemetry state block parses and `restart_request` is non-null, in a comment
   this binding may consume: the pinned instance's comment, or the legacy
   un-suffixed one. An instance-suffixed comment under an unpinned binding is
   another machine's writer and is report-only (`unbound-instance`).
3. It is not running now: `claude agents --json`, name match plus
   `kind == "background"`, the same liveness test `lane-launcher.sh` uses.
4. The circuit breaker has room in the rolling window (`--max-restarts` attempts per
   `--window-hours`; a launch that failed or never came up spends budget too).

Condition 3 makes the predicate self-clearing: once relaunched the lane is running,
so a `restart_request` it has not yet rewritten cannot fire a second restart, and
the consumer never patches a comment another identity owns. The relaunch goes
through `lane-launcher.sh restart <lane>`, which carries the lane's prompt, model,
effort, settings and plugin profile from the same config. `claude respawn` is not
used, because a restart request exists to give the lane a fresh context
([CLI reference](https://code.claude.com/docs/en/cli-reference)).

**Only the lanes' own comments count.** The sentinel is public, so anyone who can
comment on a telemetry issue can post a lookalike carrying `restart_request`. The
consumer reads only comments written by the lanes' write identity, resolved once
per run, before any lane is read, in this order:

1. `gh api user` reports a User: that login (a personal or machine-user token).
2. That call fails or reports a Bot: `<slug>[bot]` from `--app-slug <slug>`.
3. A Bot report with no `--app-slug`: the reported login, plus `[bot]` when missing.

Anything else, or a login outside `[A-Za-z0-9_-]` plus an optional `[bot]`, exits 4
before any lane is read: the run acts on nothing rather than falling back to any
author. Run the consumer under the account its lanes write as, and pass
`--app-slug` when that is an App installation token; the skill passes the
`lane_app_slug` option as `--app-slug` on every call, and an empty or unrendered
value reads as no slug. `print-schedule` carries a passed `--app-slug` into every
command it emits, so a schedule printed through the skill holds the slug
`lane_app_slug` had then. That slug comes after the one the skill passes, so it
wins: after changing or clearing the option, print and register the schedule
again.

- **Pointer:** how an installation token's writes are attributed,
  [Authenticating as a GitHub App installation, About authentication as a GitHub App installation](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/authenticating-as-a-github-app-installation#about-authentication-as-a-github-app-installation).

## Operator setup: registering the schedule

Registration is an **operator action**; neither the script nor the skill ever
registers, edits, or deletes a scheduled task. Run `print-schedule` for commands
generated from your machine's real paths; `--write-script` also writes the tick
script the recommended commands run:

```bash
bash "<skill-dir>/scripts/restart-consumer.sh" print-schedule --write-script --data-dir "<plugin-data>"
```

It emits, for Windows first (matching the `ClaudeCodeOtelPrune` precedent in the
observability skill, which owns the same `schtasks` posture):

- a `schtasks /Create ... /SC MINUTE /MO <interval>` poll task and a
  `/SC ONLOGON` companion for cold start after reboot, both `/RU "%USERNAME%"
  /IT /RL LIMITED`: run as the logged-on user, no elevation, no stored
  password. The `/TR` payload (the tick script, or the skill form's prompt)
  carries `run`, and `run` is required, because the script's default action
  is the read-only `check` and a schedule registered without it would report
  forever and relaunch nothing;
- the matching `schtasks /Delete` reversals;
- the cron/launchd/systemd-user equivalent for macOS/Linux.

Run every `schtasks` line from **cmd.exe**, each on one line as printed, and not from
Git Bash, whose MSYS path conversion rewrites `/`-style options (`schtasks
/Query` becomes an invalid `C:/Program Files/Git/Query` argument). The emitted
`/TR` paths are Windows-form (`cygpath -w`), since cmd.exe cannot use the
MSYS-form paths Git Bash resolves.

**Verify:** from cmd.exe, `schtasks /Query /TN "HarnessOps Lane Restart
Consumer"`, then `schtasks /Run /TN "HarnessOps Lane Restart Consumer"` and
confirm a fresh `last-cycle:` on the consumer's **telemetry comment**. That one
signal, and not a local-file alternative, is the whole check: `last-cycle:` is
written only by `upsert_own_telemetry`, which returns early unless the action is
`run`, so a fresh timestamp proves the registered task carries the required
`run` token, which is exactly the defect a registration can silently have.

The local run ledger is deliberately **not** an accepted alternative here: it
answers "did something run", where this step must answer "did a **`run`** run".
`append_ledger` is likewise gated on the action being `run`, resolving that in
favor of the `--help` contract's read-only `check` rather than the other way
round. A `check` an operator runs by hand must never move the circuit breaker's
memory, and a ledger that a `check` could write would satisfy the very check
above on the failure it exists to catch.
**Reversal:** the `schtasks /Delete /TN ... /F` lines `print-schedule` prints,
from cmd.exe.

Two scheduled forms, different trade-offs:

- **Headless skill form**: `claude -p "/harness-ops:lanes consume-restarts run"
  --permission-mode auto --permission-prompts none`. The mode is stated, never
  inherited from user settings; `--permission-prompts none` is printed only when
  the CLI that runs `print-schedule` accepts it, so regenerate the schedule after
  upgrading from an older CLI.
  Survives plugin updates (the skill resolves `${CLAUDE_PLUGIN_ROOT}` freshly at
  each invocation, so the task never embeds a plugin cache path that rots), but
  each tick is a paid model turn. Bound the spend: pin a cheap model and a hard
  cap on the scheduled command with `claude --model` and `--max-budget-usd`, read
  live from [CLI reference: CLI flags](https://code.claude.com/docs/en/cli-reference#cli-flags)
  (as of 2026-11-10; recheck when either flag leaves that table).
- **Tick script** (recommended): `print-schedule --write-script` writes
  `<data-dir>/lanes/<repo-key>/restart-consumer-tick.sh`, and the printed
  commands run it. The tick keeps the absolute entries of the writing session's PATH, finds
  the installed harness-ops at each run with `claude plugin list --json` (the
  lookup `lane-launcher.sh` uses for plugin-profiles), and runs
  `restart-consumer.sh run` with no model turn, so the scheduler records the
  reader's own exit code and a plugin update needs no re-registration. Write it
  again after the lane config path, telemetry repo or App slug changes. A tick
  that finds no enabled harness-ops, or whose lookup gives no answer within
  20 s (`LANES_PROBE_TIMEOUT_S` at write time; bounded only where `timeout`
  exists), exits 4; the consumer's telemetry comment
  then goes stale in the morning brief, which is the designed detection.

Windows-first posture, inherited from the precedent: the Windows commands are
concrete and tested for shape; the macOS/Linux lines are equivalents, not a
parity claim.

### Unverified (labeled, not assumed)

- **Fully-logged-off operation.** `/IT` runs the task only while the user is
  logged on (a locked session qualifies). Running logged-off needs the S4U form
  (`/RU <user> /NP`), which is **UNVERIFIED** here, since nothing was registered on
  the authoring machine. Until verified, treat coverage as "logged on or
  locked", not "always".
- **Whether a `claude --bg` lane launched from a scheduler-spawned process
  outlives that process on Windows** (job-object process-tree kill is the
  hazard). **UNVERIFIED.** The consumer degrades safely rather than assuming:
  after each relaunch it re-polls `claude agents --json` and records a `failed`
  row (exit 5, flagged in its telemetry) when the lane never appears, so if
  the assumption is false the symptom is loud, attributable, and rate-limited
  by the circuit breaker instead of a silent restart storm.

## Observability (the consumer must not become the next silent gap)

- **Morning-brief surfacing.** On every `run` the consumer upserts its own
  sentinel-marked comment (marker `harness-ops:restart-consumer`) carrying the
  same `lane:` / `last-cycle:` / `flags:` header `morning-brief.sh` already
  parses. The comment must land on the one issue that reader resolves, so the
  consumer's default discovery reuses the brief's own `recurring` body-marker search; when that
  finds nothing it falls back to an open `recurring` issue carrying body line 1
  `<!-- harness-ops:lane-telemetry marker=restart-consumer -->` (`Track restart-consumer loop-lane telemetry`) and opened by the write identity, which the brief reads only when both
  tools are pinned to it (each has a `--telemetry-issue`). When the comment
  lands on the brief's issue, the consumer appears in
  `/work-items:morning-brief` with no reader change and inherits its
  `STALE (>Nh)` detection. A consumer whose schedule stops firing surfaces as
  a stale lane, which is exactly the failure a run log alone would miss. With
  no resolvable issue at all, the run degrades loudly to ledger-only with a
  warning naming the fix.
- **Run ledger.** A `run` appends a JSONL row under
  `<data-dir>/lanes/<repo-key>/restart-consumer.jsonl` for each lane whose
  decision is an **incident** (`restarted`, `failed`, `error`, `api-error`).
  That file is the detail layer, and the circuit breaker's memory (default:
  max 3 relaunch attempts per lane per rolling 24 h; a tripped breaker exits 5 and flags the
  telemetry). The breaker counts attempts, not successes: `restarted` and
  `failed` both spend budget, so a launcher that keeps failing, or that returns
  success while the background lane never appears (the Windows hazard above),
  stops after the configured number instead of re-attempting a pull, a
  marketplace refresh, and a launch on every tick forever. The pre-launch read
  failures (`error`, `api-error`) are ledgered but deliberately not counted, so
  a transient forge outage never spends a lane's restart budget.
  The routine per-tick decisions are reported and land in the telemetry comment
  but are not ledgered: on a 15-minute schedule they would add hundreds of rows
  a day, forever, to a file the breaker re-reads once per lane per tick, and
  none of them can change a breaker verdict. The file therefore grows with
  incidents rather than with the polling interval, and stays append-only. A
  rewrite-the-file pruner would put the breaker's own memory at the mercy of a
  bug in the pruner.
- **The breaker fails closed.** A ledger that does not parse reports the budget
  as **spent**, with a warning naming the file. The opposite (treating an
  unreadable ledger as zero restarts) would silently restore the full budget on
  exactly the file a crashed writer left behind, turning corruption into an
  unbounded restart loop.
- **One mutating run at a time.** A `run` holds an O_EXCL lock sentinel
  (`<data-dir>/lanes/<repo-key>/.restart-consumer-lock`, the idiom the
  observability prune's `.prune-in-progress` established) across the whole
  read → decide → relaunch → append span. This is not theoretical: the
  registration above is **two** scheduled tasks, and at logon the poll and the
  `ONLOGON` companion both fire, and Task Scheduler's instance policy is per task,
  so it cannot serialize them. Unsynchronized, both read the same breaker count,
  both relaunch, and one lane name ends up with two `claude --bg` sessions and
  two `restarted` rows for one effective restart. A run that cannot take the
  lock skips cleanly: exit 0, a `lock-held` flag, nothing launched and nothing
  written. A lock left by a hard-killed run (no EXIT trap) is reclaimed so an
  unattended schedule cannot wedge permanently, but **age alone never
  reclaims**: the holder records its PID *and a boot identity*, the one-hour
  bound only decides when to ask, and a lock whose owner is still alive stays
  held however old it is. The boot identity matters because `kill -0` proves
  only that some process holds that number, and after a reboot it is very likely
  reused; a lock from a previous boot is reclaimed whoever holds its PID now,
  and where no boot identity is available a live PID only defers the reclaim to
  a hard 24-hour ceiling. That
  matters because a legitimate run can outlive any bound: `lane-launcher.sh`
  does an unbounded `git pull --ff-only` and marketplace update before launch.
  Failing to create the lock is separated from losing the race: an unusable lock
  **store** (mistyped path, permissions, unavailable volume) exits 4 loudly
  rather than reporting `lock-held` and exiting 0, which would let an unattended
  consumer log healthy ticks forever while processing nothing. `check` and
  `--dry-run` mutate nothing and never contend.
- **Exit codes are honest.** A relaunch that fails, never comes up, trips the
  breaker, or a lane whose telemetry could not be read (`api-error`, never
  conflated with `no-state`, which means "the lane did not ask") exits 5; Task
  Scheduler history shows the non-zero result under the offline script form.
  Under the headless skill form it shows `claude -p`'s own status instead: the
  script's exit code reaches only the model, as a tool result. There the
  failure signal is the `flags:` line of the consumer's telemetry comment, or a
  stale `last-cycle:` when the script never reached its telemetry write. A tick skipped for the
  lock is exit 0: it is a correctly-serialized no-op, not a failure.

## Telemetry binding per lane

Optional `lanes[].telemetry` config keys (`issue`, `marker`, `instance`, `repo`)
bind a lane to its telemetry comment; every one has a working default (issue
resolved by the `recurring` label and exact line-1 `<!-- harness-ops:lane-telemetry marker=<lane> -->` body marker on an issue opened by the
write identity or by the lane's `telemetry.author`, marker matched by the shared
sentinel plus a `restart_request`-bearing state block in a comment by the write
identity, instance unpinned, repo
defaulting to the consumer's `--target-repo`). Anyone can open an issue carrying that
marker, so a marker match by any other author is skipped with a warning
naming it, and with no match left the lane reports `no-telemetry`. A bound `marker` names a lane
**type** and matches every writer instance of it, since a live comment's marker
carries the loop-lane convention's `@<instance>` writer suffix; pin one instance
with `instance`, or by writing the suffix into `marker` itself. Unpinned, a
suffixed writer's request is observed but never consumed. It reports as
`unbound-instance` and relaunches nothing, since a sibling machine's ask must
not start this machine's lane; only the legacy un-suffixed comment is
actionable without a pin.
