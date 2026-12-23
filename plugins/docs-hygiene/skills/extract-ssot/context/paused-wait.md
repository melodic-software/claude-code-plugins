<!-- GENERATED from lib/paused-wait.md by scripts/sync-shared-copies.sh. Do not edit this copy:
edit the canonical source, then rerun the script. -->

# Paused wait and account switch

Read this while paused. It holds the two rules that bind only a paused lane, then how a loop lane
applies them: the `latched_account` field, the read, the decision at pause entry and on each wake and
Monitor tick, and the telemetry event.

## Rules while paused

- **Monitor while paused:** a paused consumer **must** arm a session Monitor on the snapshot file
  and re-evaluate on every write: the file carries an **`account.email` field when the writer could
  attribute the observation**, so a write is still the signal that the windows changed under you
  (account switch, another session's refresh).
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

## The `latched_account` field

The durable state block carries `latched_account` beside `rate_limit_latch` and `paused_until`. It
is the first 16 hex characters of the SHA-256 of the `account.email` on the snapshot that tripped,
not of the address `.claude.json` names now: the snapshot can be up to 10 minutes old and may
describe an account the operator has since left. It is a fingerprint because the telemetry comment
is public and the floor forbids printing the address. Write it in the same write as `paused_until`.
It is `null` or absent when the lane is not paused or that snapshot has no `account.email`; both
read as no latched account. The unsalted short hash keeps the address from casual readers only;
anyone holding a candidate address can confirm it.

## Reading the account

```shell
set -o pipefail
fp() { jq -er "$1"' | strings | select(length >= 3 and length <= 254 and contains("@") and all(explode[]; . >= 32 and . != 34 and . != 92 and . != 127))' | { sha256sum || shasum -a 256; } 2>/dev/null | cut -c1-16; }
fp .oauthAccount.emailAddress < "${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json"
```

The file goes in on stdin, never as a path argument, so the read does not depend on how a `jq`
build resolves paths. The hash step falls back to `shasum -a 256` where `sha256sum` is absent. The `select`
is the snapshot writer's shape whitelist (reader contract, "Snapshot file shape"), so a corrupt value such as
`logged-out` is not an account. A non-zero exit (file absent, unparsable, key missing, not a string,
or not email-shaped) means **cannot attribute**; discard the output. A failed `jq` still leaves the
hash step printing the hash of empty input, `e3b0c44298fc1c14`; that value is never a fingerprint,
so it also means cannot attribute. The address never reaches the output or a command line.

Read the snapshot file once into a variable and derive everything from that copy: `snap=$(cat
"$HOME/.claude/rate-limits/rate-limits.json")`, then `printf '%s' "$snap" | fp .account.email`
for the fingerprint and the same `printf` into `jq` for `captured_at` and the windows. Never reopen
the path between them: another session's write can replace the file, and a fingerprint from one
snapshot beside windows from another attributes the windows to the wrong account.
The copy's age comes from the same read, never from an estimate:
`printf '%s' "$snap" | jq -r 'now - (.captured_at | fromdateiso8601) | floor'` prints it in
seconds; above 600, or a `jq` error, is stale.

`.oauthAccount.emailAddress` is internal Claude Code state, not a documented surface. Its
verification record is the recheck trigger in the `rate-limits` reader contract
(`plugins/rate-limits/reference/reader-contract.md` in the marketplace repository, cited for
provenance only).

The Monitor armed on the snapshot file fires on each write by rate-limits's mod, headless sessions
included, under the mod's machine-wide write floor. Between writes a paused lane still wakes on its
`ScheduleWakeup` schedule, whose maximum delay ([let Claude choose the interval](https://code.claude.com/docs/en/scheduled-tasks#let-claude-choose-the-interval)) bounds how late a switch is seen.

## At pause entry

1. Fingerprint the `account.email` of the snapshot copy the trip was read from, the one that gave
   `paused_until`. No `account.email`: the entry is **unattributed**, so `latched_account` stays
   `null`.
2. Write `paused_until` and `latched_account` together.
3. Read the `.claude.json` fingerprint. Stay paused when it cannot be attributed, when
   `latched_account` is `null` (nothing to differ from), or when the two are equal. Different: the
   operator switched after that snapshot, so apply step 4 below at once.

## On each wake and each Monitor tick

1. Read the fingerprint. Cannot attribute: no switch is detectable, so keep the latch and continue
   the ordinary re-evaluation (the latched pause end still applies).
2. `latched_account` absent and the read succeeds: the pause began unattributed, so there is no
   switch to detect. Record the fingerprint as `latched_account` and continue the ordinary
   re-evaluation.
3. Fingerprint equals `latched_account`: no switch; continue the ordinary re-evaluation.
4. Fingerprint differs: re-evaluate against the new account with a snapshot copy that is fresh
   (`captured_at` within 10 minutes) and whose `account.email` fingerprint equals the new one. Apply
   the per-window rule from `SKILL.md`: a window that is absent or absurd is unknown, and the other
   window still counts.
   - Every plausible window below the inlined floor's **Pause threshold (fixed)**: **resume**.
     Clear `rate_limit_latch`, `paused_until`, and `latched_account` together, and resume the
     lane's normal work and schedule.
   - Any plausible window at or above that threshold: **re-latch**. Stay paused, rewrite
     `paused_until` to the new account's pause end (the floor's Pause end rule) and
     `latched_account` to the new fingerprint. `rate_limit_latch` stays set.
   - No plausible window (no fresh, attributable snapshot, or neither window usable): windows are
     **unknown**. Clear `rate_limit_latch`, `paused_until`, and `latched_account`, resume, and run
     reactive-only.
5. On a switch, add one `account-switch:` line to that cycle's report, `resumed`, `re-latched`, or
   `unknown`. Never write the address or the fingerprint into the report.

A resume through step 4 leaves no `paused_until` behind: a future value there reads as a live pause
to the instance-collision check and is misread harmfully.

## Account-switch dialog on `--bg` lanes

Since Claude Code `v2.1.339` ([changelog 2.1.339](https://code.claude.com/docs/en/changelog#2-1-339),
items `2.1.339-002` and `2.1.339-003`), resuming a session after the operator switches accounts can
trigger a different-account confirmation dialog that stalls an unattended `--bg` lane with nobody to
answer.

Set `CLAUDE_CODE_DISABLE_ACCOUNT_DIALOG=1` **strictly on explicit account-switch-aware `--bg`
lanes** that launch with this paused-wait contract in place. Never set it globally in user
`settings.json` or a login shell profile: the dialog guards account identity on ordinary
interactive and non-lane sessions.

- **Pointer**: check [env-vars: Variables](https://code.claude.com/docs/en/env-vars#variables) and
  [changelog 2.1.339](https://code.claude.com/docs/en/changelog#2-1-339) live for the variable's
  exact semantics. **As of**: 2026-12-20 (docs-lag: `env-vars#variables` does not yet document the
  variable). **Recheck trigger**: `env-vars#variables` documents
  `CLAUDE_CODE_DISABLE_ACCOUNT_DIALOG` or a release changes how `--bg` sessions handle an account
  change mid-session.
