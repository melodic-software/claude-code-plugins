# Autonomy ladder (merge authority): exceptions

**A safer argument still wins.** The paired-argument exception
([policy](topology-autonomy-ladder-policy.md)) lifts only the *raise* restriction, and the raise is
mutually exclusive with a safer cap by grammar: every merge-dimension argument value other than
`c3-this-run` only ever selects a lower rung, so an invocation naming `autopilot` and an explicit
`human-only` merge rung merges nothing. The resolution order is tracked rung, then the paired
raise, then the C5 hold.

**The paired raise never widens an unattended merge.** The unattended merge path
(`/source-control:babysit-prs`, the merge gate's `--unattended`) takes its rung only from tracked
files read at the pull request's base SHA and at the default branch head, the lower of each,
`merge.rung` in `config/pr-pipeline.yaml` (or legacy `docs/conventions/pr-pipeline.yaml`) and the tracked merge rung, lowered by the human-set rung cap and any demotion record. No invocation
argument reaches it, so `autopilot --merge c3-this-run` widens a worker-tier run and never an
unattended merge.

**The partition tests the PR, not the item's stamp.** The one class it applies, C5, a lane
derives from the pull request, never from a recorded class. C5 follows the code's
provenance, which "dominates every other property": a cross-repository head, or an author neither
attested by the provider as an owner or member of the base repository nor attested by that
repository's own team-tracked config as a trusted internal bot (an outside collaborator pushing a
base-repository branch is external despite a same-repository head; a missing or unreadable signal
fails closed to C5). A fork PR closing an internally classified C2/C3 item is therefore still
outside the exception; a repository-owner allowlist is not a trusted-author list and never stands in
for that test. The internal-bot attestation is itself a recorded, reviewed trust grant on the
tracked config: exact bot identities, read only from the target repository's team-tracked config on
its default branch (never any working tree, argument, or other layer), fail-closed to the empty
set when unset, never bypassing the fork test and never weakening a dependency-manager merge hold.
The key, its grammar, and its composition rules are owned by the babysit lane's config
reference (`plugins/source-control/reference/config-resolution.md`,
`babysit_loop_trusted_internal_bot_logins`). The diff feeds no class into the rung test, and a
PR whose diff cannot be read fails closed to escalation. The partition's verdict attaches to the exact head SHA it examined: any push after the
verdict, whether the pre-escalation resolver's or the merge-capable worker's own fix, re-derives
the verdict on the new head before any merge, so no head merges that the partition never examined.

Every PR this exception reaches that is blocked on a **machine-escalated** `needs-human` item, a
contradictory or security-relevant **machine-authored** review thread, or an open finding gets a
**fresh frontier-tier subagent** dispatched to resolve the blocker, sharing no context with
whatever produced the PR ([capability-aliases-windows.md](capability-aliases-windows.md)), and holding the PR's own worker lease for the duration, before the
deterministic merge gate runs; the gate itself is never bypassed or weakened by this exception, only
the human-ratification step ahead of it is replaced by an independent agent's resolution for this
single run. The tier is resolved through [capability-tiers.md](capability-tiers.md),
[capability-aliases-tiers.md](capability-aliases-tiers.md), and
[capability-aliases-windows.md](capability-aliases-windows.md), never a family alias fixed in
a lane.

**What the dispatch never reaches.** Human blocking feedback, whether a `CHANGES_REQUESTED` review,
explicit human blocking language, or an unresolved inline human thread, remains a stop-and-ask
condition that escalates and is never resolved past; this exception does not amend a lane's own
human-feedback contract. Nor does it reach an **operator-parked** item: [escalation.md](escalation.md)'s role label marks parked
and machine-escalated items alike, and only the machine marker separates them, so an item without
that marker stays the attended queue's and draws no dispatch. Merge conflicts route to a lane's
dedicated conflict-resolution path and integrate merge-only; this exception never authorizes
rebasing a PR branch, which would need a force-push the lanes forbid.
