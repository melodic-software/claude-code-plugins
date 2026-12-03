# Loop-lane convention

Owner contract for shared concerns across loop lanes (`work-loop`, `attend-queue`, `babysit-loop`).
Each mechanic stays in its owning plugin or sibling convention; this hub routes to focused `<5 KB`
spokes.

## Shared factory glossary

Look up cross-repo factory terms (`Activity`, `Conveyor`, `Reconciler`, `Slot`, `Token broker`,
`Trust root`, `Unblock`, `Upkeep`, `Verifier`) on demand before naming workflows, labels, or
sections:
[Shared factory glossary](https://github.com/melodic-software/standards/blob/main/standards/process/factory-glossary.md).

## Spokes

| Topic | Spokes |
|---|---|
| <a id="contents"></a><a id="1-three-session-topology"></a>Topology & merge authority | [topology.md](topology.md), <a id="autonomy-ladder-merge-authority"></a>[policy](topology-autonomy-ladder-policy.md), [exceptions](topology-autonomy-ladder-exceptions.md) |
| <a id="lane-write-identity"></a>Write identity | [launch](topology-write-identity-launch.md), [checks](topology-write-identity-checks.md), [residuals](topology-write-identity-residuals.md) |
| <a id="2-escalation-contract"></a><a id="when-work-stops-for-the-owner"></a>Escalation & owner stops | [escalation.md](escalation.md), [owner stops](escalation-owner-stops.md), [cost & phase](escalation-owner-cost-and-phase.md), <a id="the-owners-standing-direction"></a>[hold labels](escalation-owner-holds.md), [standing direction](escalation-owner-direction.md) |
| <a id="cross-lane-pr-hold"></a><a id="escalation-record-write"></a>PR holds & records | [pr hold rules](escalation-pr-hold-rules.md), [notes](escalation-pr-hold-notes.md), [record write](escalation-record-write-contract.md), [launch mode](escalation-record-write-launch-mode.md) |
| <a id="out-of-band-notification-seam"></a>Out-of-band notifications | [hook](escalation-notifications-hook.md), [routing](escalation-notifications-routing.md) |
| <a id="3-capability-tiers"></a><a id="alias-binding"></a><a id="rate-limit-windows"></a>Capability tiers & aliases | [tiers](capability-tiers.md), [aliases](capability-aliases-tiers.md), [gaps](capability-aliases-gaps.md), [windows](capability-aliases-windows.md), [rate-limit windows](capability-rate-windows.md) |
| <a id="4-loop-layer-invariants"></a>Loop-layer invariants | [pacing](invariants-pacing.md), [cycle budget](invariants-cycle-budget.md), [telemetry](invariants-telemetry-comment.md), [collision](invariants-telemetry-collision.md), [stalls](invariants-stalls-no-progress.md), [usage](invariants-stalls-usage-sample.md), [sandbox](invariants-sandbox.md), [preamble](invariants-preamble.md) |
| <a id="5-consumers-and-launch-surfaces"></a><a id="permission-modes"></a>Consumers & permissions | [consumers](consumers-table.md), [notes](consumers-notes.md), [permission modes](consumers-permissions.md) |
| <a id="6-rate-limits-binding"></a>Rate-limits binding | [contract](rate-limits-binding-contract.md), [identity](rate-limits-binding-identity.md), [gaps](rate-limits-binding-gaps.md) |
| <a id="7-operator-steering-through-github-state"></a><a id="confirm-then-record"></a>Operator steering | [actions](operator-steering-actions.md), [confirm-then-record](operator-steering-confirm.md) |
| <a id="8-scheduled-reader"></a><a id="9-designing-a-new-pipeline"></a><a id="versioning"></a>Reader, design & versioning | [scheduled reader](scheduled-reader.md), [new pipeline & versioning](designing-a-pipeline.md) |
| Output & posting contracts | [lane-output-format.md](lane-output-format.md), [posting-lanes.md](posting-lanes.md), [CHANGELOG.md](CHANGELOG.md) |
