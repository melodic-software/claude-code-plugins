# Escalation record write: contract

Every escalation an autonomous lane files (`work-loop`, `babysit-loop`; the attended queue answers
escalations, it does not file them) also writes a local **escalation record** in the same step that
files the tracker item, **immediately before** it posts the marker comment: a new JSON file created
with the **Write tool** at
`.claude/lane-escalations/<UTC-stamp>-<item>-<lane>.json` in the session's checkout, with stamp
`YYYYMMDDTHHMMSSZ` and `<item>` the tracker item number (e.g.
`20260726T031500Z-1234-work-loop.json`). The record carries the machine-readable shape of the
escalation the tracker item already holds:

```json
{"schema":"loop-lane/escalation-record@1","lane":"work-loop","kind":"escalated",
 "repo":"<owner>/<repo>","item":"<tracker item URL>",
 "summary":"<the marker comment's one-line question>","written_at":"<UTC ISO-8601>"}
```

`kind` mirrors the marker comment's `kind` token. The write is a signal. No lane reads
the record back, and the tracker item stays the escalation of record.

**Ignoring the record directory is the lane's own preflight, not a consumer obligation.** Because
the write is unconditional, an unignored directory strands an untracked file in the working tree a
lane runs its gates against, and a careless `git add` could commit the escalation detail.
Nothing delivers a tracked ignore rule into a consuming repo, since this marketplace's root rule
covers only its own dogfooding checkout and a plugin ships no consumer-side `.gitignore`, so a lane that
depended on the consumer having added one would break for every existing consumer that upgrades
without noticing. Each lane therefore closes this itself, once at lane start, before any cycle runs:
if `git check-ignore -q .claude/lane-escalations/` reports the path unignored, append
`/.claude/lane-escalations/` to `$(git rev-parse --git-common-dir)/info/exclude`. That file is
per-clone and untracked, shared across the clone's worktrees, so the repair needs no consumer
change, alters no tracked file, and cannot itself dirty the tree. A consuming repo may still add the
rule to its tracked `.gitignore` through its lane-enabling adoption change, which is the durable
form and is carried to every clone. The preflight then finds the path already ignored and does nothing.
Three rules make the signal deterministic:

- **Write tool, never a shell redirect.** Only a `Write` tool call emits the `PostToolUse` event
  the hook below keys on; a shell redirect writes the same bytes but emits only a `Bash` tool
  event, which the hook's `Write` matcher never sees.
- **One record per newly filed escalation.** What suppresses a duplicate is the read the lane
  already performs before escalating: an item that already carries its marker for this kind, such as
  an idempotent label re-convergence, is not a new escalation, so
  the cycle files no second comment and writes no second record. Within that rule the
  `<UTC-stamp>-<item>` filename is unique, so each newly filed escalation is a fresh `Write`
  (never an `Edit`) producing exactly one hook event.
- **Record first, marker second, and the failure direction is chosen.** The two writes are not
  atomic, and a lane can stop between them. Written in this order, a stop after the record leaves
  an escalation with no tracker comment; the next cycle reads no marker, re-escalates, and writes a
  second record, a duplicate notification recoverable by the human who receives it. The reverse
  order fails the other way and cannot be recovered: a stop after the marker post leaves the marker
  standing with no record ever written, and that standing marker suppresses the record on every
  later cycle, so the out-of-band notification for that escalation is lost permanently. Ordering is
  what makes the notification fail loud rather than silent; no reconciliation pass is needed, and none
  would be reliable, since a compensating write can stop in exactly the same window.

**Background-job launch mode.** The tracker marker comment is the escalation of record whether or
not the record file was written. A loop lane must not call `EnterWorktree` (the terminal would end
the long-lived orchestrator session). Launch a background lane from inside an isolated linked git
worktree to keep the record Write; a background launch from a checkout that is not a linked
worktree may have the Write refused or landed in an auto-created worktree. Which launch conditions
let the record file be written is a harness behavior this convention does not verify. The
work-loop skill's "Background-job launch mode" paragraph in
[`SKILL.md`](https://github.com/melodic-software/claude-code-plugins/blob/main/plugins/work-items/skills/work-loop/SKILL.md)
owns that text and its verification record.
