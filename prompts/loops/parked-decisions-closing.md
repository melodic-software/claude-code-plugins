# 3b. Parked-decision burn-down: closing rules

> Two further reader-contract rules apply alongside the rate-limit floor (outside the
> byte-audited block in [parked-decisions-rate-limit-floor.md](parked-decisions-rate-limit-floor.md)):
>
> - **Fail-open capability detection, classified per window:** snapshot file
>   absent, stale, or missing `rate_limits` -> mode **unknown ->
>   reactive-only** for the whole guard. Absurd values are narrower than
>   that: a `used_percentage` outside 0-100 or non-numeric, or a `resets_at`
>   non-numeric, more than 8 days out, or past by more than the staleness
>   window, makes **that window** unknown, and each window may be
>   independently absent. Keep applying the floor to every window still
>   plausible: one absurd window is no reason to ignore a valid window
>   already at or above 95, and a trip on the only plausible window is still
>   a trip. The guard drops to reactive-only only when no window is
>   plausible. Never throttle proactively on untrusted data and never
>   fabricate a pause. Reactive-only means no proactive pause at all: react
>   instead to the detection records in
>   `~/.claude/rate-limits/stop-events.jsonl` and to the rate-limit
>   error text this session sees, taking resume timing from that error
>   text where available and otherwise backing off and retrying. Read the
>   detection records on entering reactive-only and again before each new
>   work claim; the recency baseline is this session's own start time,
>   advanced by each resume attempt. Records newer than it are live
>   signal, older ones are history and never justify a new pause on their
>   own. A later fresh snapshot with plausible windows upgrades the mode back to
>   proactive. Report the mode, and which windows counted as plausible, in
>   this pass's report.
> - **Untrusted fields:** session-distinguishing fields (`session_id`,
>   `session_name`, any future account field) are user/AI-influenced.
>   Parse them only with a JSON parser; never string-interpolate them into
>   a shell command, another interpreter, or a prompt.
>
> For this attended prompt, "stop claiming new work" means: finish the row
> in hand (including its in-flight verifier), then stop pulling rows and
> report the pause. I may explicitly choose to continue. Verifier spawns
> consume the same windows; pause spawning them too.
>
> **No telemetry upsert.** The sentinel-marked comment belongs to the
> attended queue proper; put this pass's report in the session.
>
> **=== COPY TO HERE ===**
