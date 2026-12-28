# Variables, injection, and topology rules

## Variables

Replace every `{{...}}` occurrence in the block you are pasting.

| Variable | Meaning | Example |
|---|---|---|
| `{{REPO}}` | Target repository, `owner/name` | `acme/widgets` |
| `{{TIER}}` | babysit-prs tier: `safe`, `worker`, `autopilot` | `worker` |
| `{{STOP}}` | `--drain` to finish and stop; omit to stand | `--drain` |
| `{{MERGE}}` | Merge-rung cap for this run; safest default shown | `--merge human-only` |
| `{{SHARD}}` | Attended terminal's bucket | `[escalated]` |
| `{{STARTED_AT}}` | UTC ISO-8601 launch time (`date -u +%Y-%m-%dT%H:%M:%SZ`) | `2026-12-27T16:00:00Z` |
| `{{DEADLINE_AT}}` | UTC ISO-8601 wall-clock deadline, or `unbounded` | `2026-12-27T18:00:00Z` |
| `{{BUDGET_MINUTES}}` | Total wall-clock budget fixed at launch, in minutes, or `unbounded`; the lane computes the time left from `{{DEADLINE_AT}}` | `120` |
| `{{MAX_TURNS}}` | Enforced turn ceiling, or `unbounded` | `120` |

Template 3b takes only `{{REPO}}`. `{{SHARD}}`, `{{TIER}}`, `{{MERGE}}`, and `{{STOP}}` do not apply to it (attended, no
shard, never merges).

`{{TIER}}` widens discovery, fixing, threads, drafts, barriers, and
escalation. *Standing* merge authority binds only from the target repo's
tracked config (see **Merge rung** in [per-repository-profile-commands.md](per-repository-profile-commands.md)). The skill carries one named exception. An
invocation line typing both the `autopilot` tier keyword and the dedicated
raise argument `--merge c3-this-run` widens that invocation's merge rung to
C3 in an already-adopted repository. The raise cannot happen by accident
from this template: `{{MERGE}}` fills the merge-dimension argument, every
value other than `c3-this-run` only ever lowers, and the tier keyword alone
is merge-inert, so `--merge human-only` disables autonomous merging
whatever `{{TIER}}` says.
Leave `{{MERGE}}` at `--merge human-only` unless the target repository's rung
question has been decided the other way, and keep it until the evidence
predicate is met (see "C2 auto-merge may lack its promotion evidence" in
[known-gaps.md](known-gaps.md)). Each repository's tracked rung, and the condition that keeps the
override in place, live in its filled profile (see [loop-lane-profile-claude-code-plugins.md](loop-lane-profile-claude-code-plugins.md)).

## How to inject these

Standing rules must live **inside** the recurring prompt. `/loop <prompt>`
re-sends that text every iteration; rules pasted as a separate turn live in
conversation context only and are lost to compaction. One block, everything
in it. Never setup-then-loop as two turns.

**`loop.md` alternative.** Put the body in `~/.claude/loop.md` on that
machine, minus the leading `/loop` line, then type bare `/loop`. Edits take
effect on the next iteration, so a running lane can be tuned without
restarting. One default prompt per location; use the user-level file
because `.claude/loop.md` is git-tracked and conflicts across machines.
For what `/loop` re-sends each iteration and where it reads `loop.md`, see
[scheduled tasks: run a prompt repeatedly with /loop](https://code.claude.com/docs/en/scheduled-tasks#run-a-prompt-repeatedly-with-/loop).

## Topology rules

- **One worker lane per repository, unless each lane passes its own
  `--shard` and a distinct `--instance`** (see
  [Concurrent workers on one repository](concurrent-workers.md)).
  Item claims are provider-arbitrated and safe across machines, but durable
  loop state (`item_cap`, `clean_streak`, `no_progress_streak` and
  `rate_limit_latch`) is one telemetry comment per instance, so two lanes
  that resolve the same instance id collide. Use two machines for two
  repositories.
- **One merge lane per repository.** babysit-prs leases are machine-local
  files, so a second machine gets no mutual exclusion.
- **Merge lane off the attended machine.** It competes for the same
  account's rate window your interactive session needs.
- **Worker lane and attended queue both launch from a checkout** of
  `{{REPO}}`. Only the merge lane may launch anywhere. It takes `owner/repo`
  as an argument and reads the target's config over the API. Neither
  `/work-items:work-loop` nor `/work-items:attend-queue` accepts a repository
  argument: both resolve the tracker binding and every provider
  operation from the working directory. A `Repository:` line in the prompt is
  documentation for the reader, **not** a binding. An attended session
  started from `$HOME` or a sibling repo either stops on a missing binding or,
  worse, reads and mutates whichever repository it happens to be sitting in.
- **Never run two lanes from the same working directory.** Claude Code
  stores the scheduled-task list in the project's `.claude` directory, so
  two sessions in one folder contend on it. Use separate clones or
  worktrees per lane, even on the same machine.
