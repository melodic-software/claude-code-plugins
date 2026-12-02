# Who watches the pull request

Once a PR is out of draft, CI and the review lanes start posting, and something must answer them.
Choose who at the end of `ready` (2.5.7), and again at `monitor` entry when no choice was made.
The facts each route rests on (who can start it, what it needs, what it cannot see) are in
[native-surfaces.md](native-surfaces.md); this file holds the decision.

A dispatched subagent makes no choice here: it reports the PR number and full head sha and stops,
and the dispatching session watches ([monitor.md](monitor.md)).

## Choose who watches the PR

**Choose who watches the PR.** At the end of `ready`, and at `monitor` entry when no choice was
made, pick between this skill's monitor, a background agent, `/background`, `/autofix-pr` and the
babysit loop by whether the person is staying and whether the machine stays on, after reading the
plan's rate-limit windows: at 95% or above, report the window and the options, and the person decides. For a route only
the person can start, print it ready to run. If /autofix-pr is available in your session (gate
basis: it registers gated and needs forge CLI and cloud-session access; records in
[native-surfaces.md](native-surfaces.md)) and native suggestions are on
(`native_suggestions`, [Configuration](../../../README.md#configuration)), the person can run it instead of or
alongside this skill's monitor, with a filled-in prompt carrying this skill's review discipline. The
matrix and the prompt:
[watch-handoff.md](watch-handoff.md). When the caller passes `--unattended`,
with any action, the run omits the `/autofix-pr` suggestion and its prompt, writes
`Withheld suggestion (unattended): /autofix-pr` in its output, and does not ask the person; without
that flag it asks.

## Check usage first

Before recommending or starting any route, a cloud one included, read the snapshot file under the
rate-limit floor below and act on what it says. For how a cloud session counts against the plan,
see the rate-limits entry of
[Limitations](https://code.claude.com/docs/en/claude-code-on-the-web#limitations).

- **A window at or past 95:** report the window, its percentage and its reset in local time beside
  the recommendation, with the options: start the route anyway, switch accounts, or check the PR
  after the reset. Say which routes run until stopped. The person decides.
- **Every window in the file below it** (one window alone counts): put each one's percentage and
  reset time beside the recommendation, and say which routes run until stopped (`/autofix-pr`, a
  background agent, the babysit loop). The person decides.
- **Unknown** (no file, a stale snapshot, or no `rate_limits`; for when the status line data
  carries none, see
  [Available data](https://code.claude.com/docs/en/statusline#available-data)): say so and point
  at `/usage` beside the row the person's situation picks. For a person
  who is staying, prefer `monitor`, which stays in view, over an open-ended route; for one who is
  leaving, keep their row and say its launch is unchecked against the windows.

The check covers the moment of launch only, and nothing here checks `/autofix-pr` again once it
starts; for where it runs, see
[Auto-fix pull requests](https://code.claude.com/docs/en/claude-code-on-the-web#auto-fix-pull-requests). A local `monitor` or
loop that trips later follows the floor's drain-then-pause, which pauses only an opted-in session.

## Rate-limits floor (inlined)

Inlined **verbatim** per the loop-lane convention's inline-floor rule; provenance is the
`rate-limits` plugin's reader contract
(`plugins/rate-limits/reference/reader-contract.md` in the marketplace repository), cited for
provenance only, since an installed plugin cannot read a sibling plugin's files at runtime. A
launch decision uses the snapshot file, the threshold, the reset time and the staleness rule; the rest
applies to a watcher that opted in to pausing.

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
- **Account switch:** while paused, a consumer **MUST** read `.oauthAccount.emailAddress` directly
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

## Ask one question

"Are you staying in this session, leaving with this machine left on, or leaving with it off?"
For "left on", also ask whether this conversation should keep going or a fresh agent is enough.
When the person already said (for example "I'm heading out"), use that and do not ask. With
`--unattended`, the run asks nothing, starts nothing, and records in its output the matrix row it
would pick, writing `Withheld suggestion (unattended): /autofix-pr` for the `/autofix-pr` row;
without that flag it asks.

## The matrix

| Situation | Route | Who starts it |
|---|---|---|
| Staying | `/source-control:pull-request monitor <N>` in this session | The model, now |
| Leaving, machine stays on, this conversation should keep going | `/background` detaches this whole session | The person types it |
| Leaving, machine stays on, a fresh agent is enough | `/session-flow:continue-in-background` seeded with `monitor <N>`, a fresh background agent under this skill's full monitor discipline | The model, only on the person's explicit yes |
| Leaving, machine may go off | `/autofix-pr` with the prompt below | The person types it |
| Several open PRs, not just this one | `/source-control:babysit-loop <owner/repo>` under `/loop` | The person, or the model on request |

With native suggestions off (`native_suggestions`, resolved in SKILL.md), skip the `/autofix-pr` row
and its prompt. Recommend the first row that fits and say why in one line. A local route keeps this skill's
discipline: research-gated CI fixes and a classified reply before every fix. `/autofix-pr` fixes
what it judges clear, so the prompt below carries that discipline to it in words.

## Hand over `/autofix-pr` ready to paste

The model never runs it; it prints it filled in. Give the person:

1. The checkout to run it from: the worktree path, or a checkout of the PR head
   ([GitHub](../../../reference/providers/github/README.md#change-the-pull-request)). For how the
   command picks the PR, read
   [Auto-fix pull requests](https://code.claude.com/docs/en/claude-code-on-the-web#auto-fix-pull-requests)
   live.
2. The command, with `<N>` and the project line filled:

   ```text
   /autofix-pr Watch PR #<N>. For each review comment, verify its claim against the code first and
   reply in its thread with your verdict, valid or incorrect, and the evidence; change code only for
   a valid finding. For a CI failure, read the failing job's log and fix the root cause; never
   retry, skip or weaken a check or a test. Never merge, force-push, rewrite history, or resolve a
   thread a human opened. <project rule>
   ```

   `<project rule>` is the one convention from the repository's `AGENTS.md` or `CLAUDE.md` a fix is
   most likely to break (for example, commit subjects and the PR title stay Conventional Commits);
   drop the slot when there is none.
3. Its preconditions and limits: read the auto-fix rows of [native-surfaces.md](native-surfaces.md)
   and the live sections they point at, and list each for the person. Always add this
   repository's rule: when the base moves, run `/source-control:pull-request ready` again, which
   merges it.

When the person also keeps `monitor` running here, both push to one branch; the Mutation gate in
[monitor.md](monitor.md) "Operating rules" covers that.
