# Item state ownership

Reusable templates for the three-lane topology, plus one on-demand attended
template (3b) for the parked-decision states the standing lanes deliberately
exclude. Fill the variables, paste a block. Nothing below is specific to one
repository except the profile you fill in yourself.

The table below names every owner of every open-item state the machinery
produces, **including the states that carry more than one owner, and the
states that are deliberately or currently unowned, so contention and absence
are both visible instead of silent**. When a new state appears and no row
claims it, that is a gap to fix here, not a population to ignore.

| Item state | Owner |
|---|---|
| Raw intake (unlabeled, or the raw marker) | 3. Attended queue, `[intake]`, **jointly with** 1. Worker lane, whose cycle step 2 sweeps the same population through `/work-items:triage` under autonomous mutation authority. Two owners, unserialized. See "Raw intake has two unserialized owners" in [known-gaps.md](known-gaps.md) |
| Worker-escalated (marker kinds `escalated` and `routed-advisory`) | 3. Attended queue, `[escalated]` |
| Autonomous-eligible (role label, default `agent-ready`), unblocked | 1. Worker lane |
| Any worker-lane candidate with an open blocker (autonomous-eligible or role-less alike) | Dormant by design. `list-frontier` requires `blocked_by_count == 0`, so no lane selects a blocked item and none should: the blocker is the work. Closing the last blocker returns it to the worker frontier on the next cycle with no further action, which is why this dormancy needs no owner. But a blocker that is itself parked or unowned strands the pair, so trace the chain, never just the item |
| Ordinary tracked item, meaning priority/category labels, no raw marker, no canonical role (what `/work-items:track add` creates without `--agent-ready`; disjoint from the raw-intake row, which is the unlabeled/raw-marked state) | 1. Worker lane. The frontier is open ∧ unblocked ∧ unassigned, and `list-frontier --autonomous` *excludes* the human-gated role rather than *requiring* the autonomous one, so a role-less item is already a tier-3 candidate |
| Open PRs (drafts and `do-not-merge` included, evaluated, never force-merged) | 2. Merge lane |
| Parked human-gated (role label present, no escalation marker) | 3b. Parked-decision burn-down |
| Decision-pending status label, where the repository declares one, or Work status `needs-owner-decision` | 3b. Parked-decision burn-down. `list-frontier --autonomous` floors the label and Work status `needs-owner-decision`, but no other decision-pending string, so an item held only by another string is **jointly with 1, the Worker lane, for as long as it wears no human-gated role**: an ordinary tier-3 frontier candidate (previous row). 3b's first action on such a row is to propose normalizing it to the resolved human-gated role. See "A decision-pending label other than `needs-owner-decision` does not park an item" in [known-gaps.md](known-gaps.md) |
| Deferred-with-trigger decisions | 3b. Trigger sweep (over 3b's own populations only) |
| Wayfind HITL decision items (`wayfind: *` labels) | `/planning:wayfind work`, never 3b, never the worker lane |
| Awaiting-reporter items (the repo's needs-info status), reporter silent | Dormant by design. Reporter activity returns them to the raw-intake row |
| Recurring-item creation on due date | The consuming repo's recurring-issues automation, **external**: a repo without that workflow has this state unowned; verify it exists |
| Expired claims / leases | `/work-items:track audit`, run manually. **No scheduled sweep exists** |
| Lane telemetry issues | Lane infrastructure, excluded from every population by construction |
