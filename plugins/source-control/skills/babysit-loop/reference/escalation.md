# babysit-loop: escalation

**Immediately before posting that comment**, create
`.claude/lane-escalations/<UTC-stamp>-<item>-babysit-loop.json` (stamp `YYYYMMDDTHHMMSSZ`,
`lane` `babysit-loop`, `kind` `escalated`) with the **Write tool**: only a Write call fires the
`PostToolUse` event the notification hook keys on; a shell redirect emits only a `Bash` event the
seam's `Write` matcher never sees. **record-before-marker is load-bearing**: a stop between
the two non-atomic writes then costs the tracker comment, which the next cycle re-files, while the
reverse order strands a standing marker that suppresses the record forever and silently loses the
notification. The record path is relative to **this session's checkout**, so when
`<owner/repo>` names another repository the notification reaches the *launching* project's endpoint
and the target's tracked hook is never consulted (§2 owns why): **launching from the target
repository's own checkout is required, not preferred, whenever that repository's endpoint is the
one that must hear.** Launch a background lane from inside an isolated linked worktree to keep
the record; the convention's
[Background-job launch mode](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/contracts/loop-lane/README.md)
(`escalation-record-write-launch-mode.md`) owns why. Telemetry is the report surface, never the escalation channel.

A `claude --bg` probe from such a worktree wrote the record there; the work-loop skill's
"Background-job launch mode" verification record carries the probe.

- **Pointer**: when deciding where a background lane may launch, fetch [How file edits are isolated](https://code.claude.com/docs/en/agent-view#how-file-edits-are-isolated) live.

A non-convergence, round-cap, or pause-the-loop escalation has one extra precondition: first read
the actual content of every unresolved review thread
(`babysit-prs/reference/safety.md`, "Verify Before Escalating Non-Convergence"). Routing it
through this contract does not exempt it. Round count and thread count are never sufficient grounds.

**Pre-escalation resolution attempt, explicit-`autopilot` only.** When, and only when, this
invocation's own argument line typed both the literal `autopilot` tier argument and
`--merge c3-this-run` (the widening pair in SKILL.md "Required argument and config resolution"), a merge-eligible (C1-C4) PR blocked on a
**machine-escalated** `needs-human` item, an open machine-authored finding, or a
contradictory/unresolved **bot** review thread draws one fresh, context-independent
**frontier-tier** subagent dispatch, run under the PR's worker lease, before it escalates. A floored dimension
**withholds that dispatch outright** (the flooring rule in SKILL.md "Autonomy dimensions, tiers, and knobs"); the PR escalates override-constrained.
**Four blocker classes it never touches**: operator-*parked* items, human blocking feedback (both
already withheld at step 3), merge conflicts (the dedicated merge-only conflict worker), and C5
PRs (excluded at the rung partition). An unresolved *or uncertain* blocker escalates exactly as it
would without the exception; this widens *who tries first*, never what the gate requires.
[reference/pre-escalation-dispatch.md](pre-escalation-dispatch.md) owns the full
contract: blocker-class rationales, lease and independence requirements, the code-change worker
lifecycle, the dimension-override gate, and the re-partition a landed resolution forces before any
merge-capable invocation.
