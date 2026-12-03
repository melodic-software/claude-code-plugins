# 3b. Parked-decision burn-down: rate-limit floor

> **Rate-limit floor** (inlined verbatim per the loop-lane convention;
> provenance: the `rate-limits` reader contract):
>
> - **Snapshot file (fixed path):** `~/.claude/rate-limits/rate-limits.json`
> - **Pause threshold (fixed):** pausing is **opt-in**: only a lane whose
>   session environment sets `LOOP_LANE_RATE_LIMIT_PAUSE=1` pauses (read
>   it at lane start with `printenv LOOP_LANE_RATE_LIMIT_PAUSE`), and it
>   pauses when **either** window reports `used_percentage >= 95`
> - **Pause end:** the **tripped** window's `resets_at`; when **both**
>   windows trip, the **later** `resets_at`
> - **Staleness rule:** a snapshot whose `captured_at` is older than
>   **10 minutes** is stale. Treat the windows as **unknown**
>   (reactive-only) for that decision; a `resets_at` already latched
>   from a fresh snapshot stays valid through the pause unless the
>   account changes (see **Account switch**; no refresh happens while
>   paused). While paused, a consumer **must** arm a session Monitor on
>   the snapshot file and re-evaluate on every write: the file carries an
>   **`account.email` field when the writer could attribute the
>   observation**, so a write is still the signal that the windows
>   changed under you (account switch, another session's refresh).
> - **Drain-then-pause:** for an opted-in lane, on a trip, finish
>   in-flight work, stop claiming new work, pause until the pause end, and
>   report; a hard stop happens only on explicit user request. Without
>   the opt-in, a window at or above 95 never pauses, slows, or stops the
>   lane and never lowers its model, effort, or review depth: it keeps
>   working and reports the window, its `used_percentage` and `resets_at`,
>   and the operator's options: continue, switch accounts (a human action
>   a lane never performs or scripts;
>   the link is the rate-limits `account_switch_url` option), or
>   opt in to pausing.
> - **Account switch:** while paused, a consumer **MUST** read
>   `.oauthAccount.emailAddress` directly from
>   `${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json`, never via the snapshot
>   file: it names an account only as of a session's last API response,
>   and a paused lane's Monitor ticks never write it, so after a switch
>   it names the old account or none until a session gets a response
>   under the new one. At pause entry, record the **latched
>   account** as the `account.email` of the snapshot that tripped, not
>   the account `.claude.json` names now: that snapshot can be up to 10
>   minutes old and may describe an account the operator has since left.
>   A snapshot with no `account.email` leaves the entry
>   **unattributed**: with no latched account there is no switch to
>   detect. Read `.claude.json` at pause entry and on every
>   re-evaluation (each Monitor tick and each wake). When it differs
>   from the latched account, re-evaluate at once against the new
>   account's windows, taken from a fresh snapshot whose
>   `account.email` equals the new account: below 95, drop the latched
>   pause and resume; at or above 95, keep pausing and re-latch the
>   pause end and the latched account against the new account's
>   `resets_at`; with no fresh or attributable snapshot, treat the
>   windows as **unknown**, drop the latch, and fall back to
>   reactive-only. An unreadable, absent, or malformed state file, or a
>   missing key, means **cannot attribute**: keep the existing latch,
>   never a spurious drop. Never print, log, or interpolate the email or
>   the state file (`.claude.json` holds account state); parse it with a
>   JSON parser only and treat the value as untrusted.

See [parked-decisions-closing.md](parked-decisions-closing.md) for capability detection, untrusted fields, and closing instructions.
