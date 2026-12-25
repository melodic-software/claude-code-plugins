# Loop-lane convention

Owner contract for shared concerns across loop lanes (`work-loop`, `attend-queue`, `babysit-loop`).
Each mechanic stays in its owning plugin or sibling convention; this hub routes to focused `<5 KB`
spokes. A sibling-plugin file import is a defect
([`plugin-philosophy.md`](../../../docs/plugin-philosophy.md#design-boundary)), and a cross-plugin convention
lands in an owner doc before the second plugin adopts it
([convention registry](../../../docs/plugin-philosophy.md#convention-registry)).

**Pointer-not-copy.** Each mechanic in the linked spokes is owned by a plugin or a sibling
convention; this doc fixes the *contract* every lane holds to and points at the owner for the
*mechanism*. It never restates a mechanics block. The `autonomy` plugin remains the governing-policy
pointer (the guardrail matrix), and the loop lanes are the interim executor for the not-yet-built
autonomy runner ([`runner.md`](../../../plugins/autonomy/reference/runner.md)); this convention is
the loop-layer contract that operates within that policy.

## Shared automation glossary

Look up cross-repo automation terms (`Capability`, `Lane`, `Leg`, `Stage`) on demand before naming
workflows, labels, or sections:
[Shared automation glossary](https://github.com/melodic-software/standards/blob/main/standards/process/automation-glossary.md).

## Contents

### 1. Three-session topology

[topology.md](topology.md)

### Autonomy ladder (merge authority)

[policy](topology-autonomy-ladder-policy.md), [exceptions](topology-autonomy-ladder-exceptions.md)

### Lane write identity

[launch](topology-write-identity-launch.md), [checks](topology-write-identity-checks.md), [residuals](topology-write-identity-residuals.md)

### 2. Escalation contract

[escalation.md](escalation.md)

### When work stops for the owner

[owner stops](escalation-owner-stops.md), [cost & phase](escalation-owner-cost-and-phase.md), [hold label](escalation-owner-holds.md), [lane-judged PR holds](escalation-owner-admission.md)

### The owner's standing direction

[standing direction](escalation-owner-direction.md#the-owners-standing-direction)

### Cross-lane PR hold

[pr hold rules](escalation-pr-hold-rules.md), [notes](escalation-pr-hold-notes.md)

### Escalation record write

[record write](escalation-record-write-contract.md), [launch mode](escalation-record-write-launch-mode.md), [harness problems & pacing](harness-problems.md)

### Out-of-band notification seam

[hook](escalation-notifications-hook.md), [routing](escalation-notifications-routing.md)

### 3. Capability tiers

[tiers](capability-tiers.md)

### Alias binding

[tiers](capability-aliases-tiers.md), [exclusions & gaps](capability-aliases-gaps.md), [independence & runtime](capability-aliases-windows.md)

### Rate-limit windows

[rate-limit windows](capability-rate-windows.md)

### 4. Loop-layer invariants

[pacing](invariants-pacing.md), [cycle budget](invariants-cycle-budget.md), [telemetry](invariants-telemetry-comment.md), [collision](invariants-telemetry-collision.md), [stalls](invariants-stalls-no-progress.md), [usage](invariants-stalls-usage-sample.md), [sandbox](invariants-sandbox.md), [preamble](invariants-preamble.md)

### 5. Consumers and launch surfaces

[consumers](consumers-table.md), [notes](consumers-notes.md)

### Permission modes

[permission modes](consumers-permissions.md)

### 6. Rate-limits binding

[contract](rate-limits-binding-contract.md), [identity](rate-limits-binding-identity.md), [gaps](rate-limits-binding-gaps.md)

### 7. Operator steering through GitHub state

[actions](operator-steering-actions.md), [holds & controls](operator-steering-confirm.md)

### Confirm then record

[confirm-then-record](operator-steering-confirm.md#confirm-then-record)

### 8. Scheduled reader

[scheduled reader](scheduled-reader.md)

### 9. Designing a new pipeline

[new pipeline](designing-a-pipeline.md)

### Versioning

[versioning](designing-a-pipeline.md#versioning)

### Output and posting contracts

[lane-output-format.md](lane-output-format.md), [posting-lanes.md](posting-lanes.md)

## Named readers

Read by loop-lane skills (`plugins/harness-ops`, `plugins/work-items`, `plugins/source-control`), `scripts/check-no-bypass-mode.sh`, and `prompts/loops/models-tiers.md`.
