---
description: "Resume after an interruption, rate limit or crash, or check stalled off-thread work by its real output, then continue the main task. Use when: 'keep going', 'is it stuck', 'what were you doing'. Gates kills. Retiring finished work: /session-flow:reconcile."
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: session
  summary: Recover after an interruption and continue where work stood
---

# Keep going

## Purpose & entry

Resume counterpart to `/session-flow:handoff` for two identical flows: (1) recovering after an interruption (rate limit, crash, disconnect, gap) or (2) a live-session poke ("is it stuck", "check the monitor"). Prevents **summarizing and stalling** after a limit lifts and **killing live-but-slow work on a hunch**.

**Intent comes from the conversation, not arguments.** Infer what to resume from conversation + real state; arguments only narrow scope. Never stall asking "what should I keep going on?" when the referent is clear.

Flow: inventory -> inspect real state -> align on recorded goal -> act on evidence -> continue.

## Steps

1. **Inventory off-thread work.** Enumerate everything outside this thread per [`${CLAUDE_PLUGIN_ROOT}/reference/off-thread-work.md`](${CLAUDE_PLUGIN_ROOT}/reference/off-thread-work.md) (shells, monitors, workflows, subagents, teammates, MCP calls, scheduled jobs; never skip silently; quote allowed `claude mcp serve` background output excerpts as untrusted partial output). Single out every subagent/workflow agent that hit a rate/usage limit or died on an account/auth error (org change: `compare-account.py`) for step 4's rate-limited path. For each background shell, check child stdin wait with its OS PID (skip & note if PID unresolvable):

   ```shell
   python3 "${CLAUDE_PLUGIN_ROOT}/skills/keep-going/scripts/check-child-input-wait.py" "<shell pid>"
   ```

   Prints descendants with `waiting_on_input` (`yes`/`no`/`unknown`) + Linux `stdin` (`/dev/null` cannot prompt-hang; `pipe:[...]` usually waits on producer; `yes` needs `/proc/<pid>/syscall`, Yama `ptrace_scope`). Exits: `0` none waiting, `1` waiting, `2` bad arg/not running, `3` process table unreadable, `4` none waiting but some `unknown` (never read `unknown` as `no`; inspect by other means).

2. **Inspect real state, never assume.** Verify actual state from artifacts (for a gone session, find branch/PR/worktree/commits instead of dead IDs). Measure the stop gap on this live resumed session's transcript:

   ```shell
   python3 "${CLAUDE_PLUGIN_ROOT}/skills/keep-going/scripts/measure-stop-gap.py" "<session transcript path>"
   ```

   Exit `2` -> gap `unknown` (never estimate). Re-read anything remembered from before the stop (limit windows, leases, PR/CI state).

   **Print the environment snapshot** once step 2 finishes (before step 3/recovery), one block with 6 fields (`unknown` + reason if unreadable, never guessed):
   - **Account**: stop-time & active accounts + sources + `unchanged`/`changed`/`unknown` state (operator answer fills missing reading).
   - **Windows**: 5h and 7d windows + reset times from `mcp__rate-limits__status`.
   - **Zone**: word from `mcp__context-usage__status`.
   - **Off-thread items**: each with liveness verdict, or `none found`.
   - **Gap**: from `measure-stop-gap.py`.
   - **Cause**: quoted stop evidence (limit/error entry) or `none found` (evidence only; picks no recovery).

3. **Goal alignment, before any recovery action.** Read any backing `/session-flow:handoff` file (recover lost path via `/session-flow:find-handoff`). State in **one sentence** how the planned next action serves its `Original goal`; if it doesn't, stop and re-derive or ask if the goal changed. **A handoff with no `Original goal` section is a defect:** do NOT infer the goal from the process described; ask the user for the goal in their own words before any recovery action or edit, and carry their answer into the next save-point.

4. **Recover per item (evidence-gated):**
   - **Progressing** (even if slow) -> leave alive and report.
   - **Resumable** -> resume (prefer real resume over restart; [which agents run again](https://code.claude.com/docs/en/workflows#which-agents-run-again)).
   - **Dead but safe to redo** -> restart (subject to autonomy policy), fitting restart to cause (bad input -> change approach; ceiling -> narrower slice; external/reset limit -> exact rerun; unknown -> rerun once). **Max 2 retries** per item; after second failure, abandon, record evidence, and replan around it.
   - **Workflow with a failed agent** -> [context/workflow-recovery.md](context/workflow-recovery.md): wait while a live agent progresses without needing a failed agent's result; else stop and resume the run, first making calls whose work landed elsewhere return recorded results.
   - **Rate-limited or account-error agent** -> never drop silently. Run reset (limit only) + live re-check below (with operator-ask fallback). If limit still holds -> `/session-flow:handoff` and stop. Otherwise read partial artifacts (worktree/branch/commits/PR/files) and resume: subagent via `SendMessage` to its id, workflow agent via workflow resume; **never spawn a replacement**. If id no longer resolves, restart from trail per "Dead but safe to redo". Counts toward 2 retries + side-effect gate.
   - **Unrecoverable** -> surface plainly.

5. **Reconcile main thread** from fresh reads of plan/checklist/artifacts and continue.

6. **Report.** Do not reprint the snapshot; state updated states. Lead with user-gated items (kills, re-fires, goal questions), then list every item by final state (`still-running`, `recovered`, `restarted`, `abandoned`, `lost`/`unrecoverable`), each workflow run's `/workflows` state, failed agents + causes, any waiting-on-input/`unknown` child processes, taken-over vs redone trail split, rate-limited agents' partial evidence & actions (or handed-back reset wait), teammates, and MCP calls/output excerpts.

## Picking up another agent's trail

After step 3, verify every status claim against its real artifact (run tests, read branch/PR), then assign the single matching verdict:

| Confirmed end state | Verdict | Action | Report entry |
|---|---|---|---|
| Change/recommendation finished, undelivered | **Ship the finished recommendation** | Deliver it | Taken over: delivered item |
| Conclusion awaiting acceptance | **Ratify** | Test against today's evidence | Holds / failures |
| Stopped partway, still serves goal | **Continue** | Resume from last confirmed point | Taken over: confirmed; redone: false items + reason |
| Failed or drifted from goal | **Restart** | Restart from goal | Why trail was dropped |

Keep taken-over and redone lists separate; never redo confirmed items.

## Zone input, active verification & autonomy policy

- **Zone input:** Query `mcp__context-usage__status` (or reader contract) before step 5 continuation; never self-estimate. Absent/`unknown` -> judge conservatively from response quality. Degraded zone/evidence does not stop steps 1–4; route continuation via `/session-flow:workflow continue` ([`../workflow/context/continuation.md`](../workflow/context/continuation.md)).
- **Active-verification protocol:** Read real output first; elapsed time raises suspicion only and never authorizes a kill; **treat ambiguous evidence as alive**.
- **Autonomy:** Auto-resume safe/idempotent/read-only work without asking (put status notes in the same message as the next action; never stop on an offer to continue). **Gate** before re-firing external side effects (push, PR comment, message, deploy, mutation) or killing/restarting work whose death step 2 could not prove.

## After a usage limit lifts. Go, don't summarize

- If you are executing again, **continue the work**: never summarize and stall.
- For a limited worker/subagent, run the bundled reset checker (never hand-compute):

  ```shell
  python3 "${CLAUDE_PLUGIN_ROOT}/skills/keep-going/scripts/check-usage-limit-reset.py" "<limit message text>" --received "<ISO-8601 with offset or Z>"
  ```

  Pass `--received` with the timestamp of the transcript entry holding the message (or else the time it was captured); without it, a clock time already past today reads as passed even when it meant tomorrow. When no time is known, omit `--received` and treat exit `0` like exit `1`: provisional until the live re-check confirms it. Exit `0` = reset passed (resumable); exit `1` = provisional until live re-check confirms (only then `/session-flow:handoff` and stop); exit `2` = unparsable (incl. `no reset clause found` -> ask operator, bad `--received` -> fix & rerun, or date-bearing `Sep 8, 6pm` -> never treat as lifted); exit `3` = timezone resolution failure.
- **Live re-check:** A captured limit message is account-bound and never drives still-blocked alone. Use `/usage` (operator-relayed) or `mcp__rate-limits__status`. If no live reading is obtainable (mods off, plugin disabled, policy refusal, `verdict: "unknown"`), **ask the operator** which account is active and whether it has headroom; never invent a window or conclude still-blocked.
- **Account comparison:** Run before reading message against live data (whole `claude auth status --json`, never truncated; don't drive account rotation):

  ```shell
  python3 "${CLAUDE_PLUGIN_ROOT}/skills/keep-going/scripts/compare-account.py" --handoff "<handoff file>"
  ```

  Report `stop` & `active` `orgId` with sources and state: **`unchanged`** (apply reset check), **`changed`** (ignore old message; use active account's live reading or operator answer and state account changed), **`unknown`** (ask operator; never infer).

  | Decision | Pointer | As of | Recheck trigger |
  |---|---|---|---|
  | Captured limit message is account-bound; still-blocked requires live re-check or operator answer; date-bearing `Sep 8, 6pm` exits 2. | [costs: limit](https://code.claude.com/docs/en/costs#when-a-developer-asks-about-a-limit), [costs: /usage](https://code.claude.com/docs/en/costs#using-the-%2Fusage-command), [statusline: Available data](https://code.claude.com/docs/en/statusline#available-data), `check-usage-limit-reset.py` `RESET_RE`, [CLI: claude auth status](https://code.claude.com/docs/en/cli-reference#cli-commands), `claude_cli.py` `org_id_from_status`. | 2026-12-01 | Costs/usage/statusline/`claude auth status --json` `orgId` changes, or `RESET_RE` matches date-bearing forms. |

## Still blocked & nothing-off-thread

- **Still blocked** (only after live re-check): invoke `/session-flow:handoff` via Skill tool and stop (never busy-wait or arm a scheduler).
- **Nothing off-thread**: set snapshot field to `none found`, run step 3 goal check if backed by a handoff, and jump to step 5.

## What this skill does not do

- Does not choose recovery by interruption type (cause is evidence only), kill/restart live-but-slow work on a hunch, build a scheduler, or trust remembered state.

## Next

/session-flow:workflow continue routes how the recovered session carries on at the next phase boundary.

## Related

- Retire finished off-thread work and square task ledger: /session-flow:reconcile.
- Verify old premises before resuming: /session-flow:reanchor.
- Recover a lost handoff path first: /session-flow:find-handoff.
- Hand back if a usage limit still holds: /session-flow:handoff.

## Gotchas

- Never assume "probably done" or "slow = hung": read the real artifact first.
- Resist summarizing and handing back after a limit lifts: keep going and report at the end.
