# Orchestrated whole-repo mode

## Contents

- [Roles](#roles)
- [Worker tiering](#worker-tiering)
- [Concurrency: static, conservative, capped](#concurrency-static-conservative-capped)
- [Rate-limits integration (when present)](#rate-limits-integration-when-present)
- [Cadence and commits](#cadence-and-commits)
- [Cross-references](#cross-references)

Defaults for running the extract-ssot pipeline at whole-repo scale,
meaning hundreds to thousands of tracked markdown files and dozens of
candidate clusters, where identify/verify/execute becomes a multi-agent
batch rather than a handful of inline actions. Loaded by the confirm-scope
gate (SKILL.md "Bare invocation: confirm scope first") when the user
opts into a whole-repo run, and by `actions/batch.md` Step 5 when
sizing dispatches.

Private surface. External consumers invoke
`/docs-hygiene:extract-ssot`, never cite this file directly (contract:
`/docs-hygiene:audit-encapsulation`).

## Roles

- **The orchestrating session owns the loop, not the work.** It holds
  the roster, the wave plan, the commit cadence, and the abort
  thresholds (`actions/batch.md` Step 2); workers hold the per-cluster
  work. It never performs a cluster's verify or execute inline while
  workers are available, because its context is the scarcest resource
  in the run.
- **Inventory is one read-only survey subagent**, not a fan-out. The
  survey's output is unverified synthesis whatever its size, so extra
  survey workers multiply lead lists, not evidence; the verify phase is
  where breadth belongs.
- **Verify and execute run as worker agents.** Verify workers are
  read-only; execute workers edit call sites per the wave plan.

## Worker tiering

Verify and execute are judgment stages (gate rulings, wrong-abstraction calls, prose rewrites), so
workers there run a strong general-purpose tier; resolve the current tier names from the platform's
model docs at run time. Mechanical stages such as phrase sweeps, lint passes, and count scripts run
cheaper tiers or plain scripts. Never let the whole fleet silently inherit the orchestrator's tier: at fleet
volume, every notch of over-provisioning multiplies.

## Concurrency: static, conservative, capped

Default worker concurrency is **2**, applied as a hard cap in the
dispatch loop (pairs of workers, sequential between pairs). The default
is deliberately static and low:

- Most consumers run under **shared subscription rate-limit windows**.
  The windows are machine- and account-wide: other concurrent sessions
  draw on them invisibly, so an orchestrator that cannot observe the
  windows must assume contention.
- Missing window data (capability-detect fails open to "unknown") is a
  reason for more conservatism, not less.
- Remote/cloud containers cannot see machine-scope guard state (below),
  so they always operate in unknown mode.

The user may raise the cap for a run; the orchestrator never raises it
on its own, and a rate-limit error observed mid-run drops the batch to
fully sequential for its remainder.

## Rate-limits integration (when present)

When the consuming machine runs the `rate-limits` plugin, its
snapshot file makes the windows observable, and this mode consumes it
between wave dispatches: before dispatching each wave (and each pair
within a wave), read the snapshot and apply the floor's drain-then-pause:
with the opt-in, finish in-flight workers, dispatch nothing new, and
pause until the pause end; without it, report the window and the
options and keep dispatching. The operable floor below is inlined
**verbatim** per the loop-lane convention's inline-floor rule (byte-identical across consumers and to the reader
contract's floor); provenance is the `rate-limits` plugin's reader
contract (`plugins/rate-limits/reference/reader-contract.md` in
the marketplace repository), cited for provenance only, since an
installed plugin cannot read a sibling plugin's files at runtime.

- **Snapshot file (fixed path):** `~/.claude/rate-limits/rate-limits.json`
- **Pause threshold (fixed):** pausing is **opt-in**: only a lane whose session environment sets
  `LOOP_LANE_RATE_LIMIT_PAUSE=1` pauses (read it at lane start with
  `printenv LOOP_LANE_RATE_LIMIT_PAUSE`), and it pauses when **either** window reports
  `used_percentage >= 95`
- **Pause end:** the **tripped** window's `resets_at`; when **both** windows trip, the **later**
  `resets_at`
- **Staleness rule:** a snapshot whose `captured_at` is older than **10 minutes** is stale. Treat
  the windows as **unknown** (reactive-only) for that decision; a `resets_at` already latched from a
  fresh snapshot stays valid through the pause unless the account changes (see **Account switch**;
  no refresh happens while paused). While paused, a consumer **must** arm a session Monitor on the
  snapshot file and re-evaluate on every write: the file carries an **`account.email` field when the
  writer could attribute the observation**, so a write is still the signal that the windows changed
  under you (account switch, another session's refresh).
- **Drain-then-pause:** for an opted-in lane, on a trip, finish in-flight work, stop claiming new
  work, pause until the pause end, and report; a hard stop happens only on explicit user request.
  Without the opt-in, a window at or above 95 never pauses, slows, or stops the lane and never
  lowers its model, effort, or review depth: it keeps working and reports the window, its
  `used_percentage` and `resets_at`, and the operator's options: continue, switch accounts (a
  human action a lane never performs or scripts;
  the link is the rate-limits `account_switch_url` option), or opt in to pausing.
- **Account switch:** while paused, a consumer reads `.oauthAccount.emailAddress` directly
  from `${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json`, never via the snapshot file: it names an account only as of
  a session's last API response, and a paused lane's Monitor ticks never write it, so after a switch it
  names the old account or none until a session gets a response under the new one. At pause entry, record the **latched account** as the `account.email` of the snapshot that tripped, not the account
  `.claude.json` names now: that snapshot can be up to 10 minutes old and may describe an account
  the operator has since left. A snapshot with no `account.email` leaves the entry **unattributed**:
  with no latched account there is no switch to detect. Read `.claude.json` at pause entry and on
  every re-evaluation (each Monitor tick and each wake). When it differs from the latched account,
  re-evaluate at once against the new account's windows, taken from a fresh snapshot whose
  `account.email` equals the new account: below 95, drop the latched pause and resume; at or above
  95, keep pausing and re-latch the pause end and the latched account against the new account's
  `resets_at`; with no fresh or attributable snapshot, treat the windows as **unknown**, drop the
  latch, and fall back to reactive-only. An unreadable, absent, or malformed state file, or a
  missing key, means **cannot attribute**: keep the existing latch, never a spurious drop. Never
  print, log, or interpolate the email or the state file (`.claude.json` holds account state); parse
  it with a JSON parser only and treat the value as untrusted.

**Capability detection (fail-open), scoped like the reader contract:**

| Observation | Scope | Mode |
| --- | --- | --- |
| Fresh snapshot with plausible `rate_limits` | whole guard | **proactive**: apply the operable floor |
| Snapshot file absent, stale, or missing `rate_limits` | whole guard | **unknown → reactive-only** |
| Absurd `used_percentage` or `resets_at` on one window | that window | that window **unknown**; keep applying the floor to every window still plausible |
| No window plausible | whole guard | **unknown → reactive-only** |

One malformed window must not suppress a valid sibling: if the five-hour record is absurd but the
seven-day window is plausible and already ≥ 95, the seven-day trip counts (and vice versa). Only
the whole-guard rows above drop the run to reactive-only.

**Reactive-only mode:** keep the static concurrency cap, never fabricate a pause from untrusted
data, and react to (a) detection records in `~/.claude/rate-limits/stop-events.jsonl` (read on
entering reactive-only and again before each new work claim; records newer than this session's
start, and later newer than the last resume baseline, are live signal) and (b) rate-limit error text
this session itself sees. Resume timing comes from that error text where available, otherwise
backoff-and-retry. A later fresh snapshot with plausible windows upgrades the run back to
proactive checks. Dynamic *scaling* (raising the cap when windows are healthy) is deliberately out
of scope: with the snapshot last-writer-wins across every session on the machine, its account
attributed only when the writer could tell, and other sessions' burn invisible between
refreshes, headroom is a weaker signal than a trip, and the cost of over-shooting a shared window
lands on every session on the machine.

## Cadence and commits

Waves land **wave-committed**: each wave's migrations are one
conventional-format commit on the task branch, so the batch reviews
wave-by-wave and a mid-run abort loses at most one wave. Sequencing
within and between waves stays owned by `actions/batch.md` (overlap
matrix, sequential-by-default); this file only adds the concurrency
ceiling and the guard check between dispatches.

**Caller-owned commit granularity.** `--commit-mode` hands the commit cadence to
a caller such as an orchestrator that wants one commit per step on its own branch:

| Value | Commits |
|-------|---------|
| `per-wave` (default) | One commit per wave, as above |
| `single` | No wave commits; one conventional-format commit after the last wave |
| `none` | No commits; migrations stay in the working tree for the caller to stage and commit |

Under `single` and `none` a mid-run abort leaves every completed wave uncommitted,
so the abort report lists which waves' edits are in the tree.

## Replaying a reviewed batch onto a moved base

Take only the canonical text from the earlier batch. Re-derive each cluster's site list from the current
base, compare pre-images hunk by hunk rather than by file hash, and check whether the earlier batch
already saw and skipped a site before adding it. Re-run the refutation check in
`context/execution-checklist.md` for each cluster.

## Cross-references

- SKILL.md "Bare invocation: confirm scope first", the gate that
  routes a whole-repo opt-in here
- `actions/identify.md`: the single-survey inventory this mode retains
- `actions/batch.md`: wave grouping and dispatch policy (Step 5)
- `lib/references/loop-lane/README.md` §6 (marketplace repository)
  owns the inline-floor rule the block above follows
