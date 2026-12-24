# Loop-lane convention

Owner contract for shared concerns across loop lanes (`work-loop`, `attend-queue`, `babysit-loop`).
Each mechanic stays in its owning plugin or sibling convention; this hub routes to focused `<5 KB`
spokes. A sibling-plugin file import is a defect
([`plugin-philosophy.md`](../../plugin-philosophy.md#design-boundary)), and a cross-plugin convention
lands in an owner doc before the second plugin adopts it
([convention registry](../../plugin-philosophy.md#convention-registry)).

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

[topology.md](../../../lib/references/loop-lane/topology.md)

### Autonomy ladder (merge authority)

[policy](../../../lib/references/loop-lane/topology-autonomy-ladder-policy.md), [exceptions](../../../lib/references/loop-lane/topology-autonomy-ladder-exceptions.md)

### Lane write identity

[launch](../../../lib/references/loop-lane/topology-write-identity-launch.md), [checks](../../../lib/references/loop-lane/topology-write-identity-checks.md), [residuals](../../../lib/references/loop-lane/topology-write-identity-residuals.md)

### 2. Escalation contract

[escalation.md](../../../lib/references/loop-lane/escalation.md)

### When work stops for the owner

[owner stops](../../../lib/references/loop-lane/escalation-owner-stops.md), [cost & phase](../../../lib/references/loop-lane/escalation-owner-cost-and-phase.md), [hold label](../../../lib/references/loop-lane/escalation-owner-holds.md), [lane-judged PR holds](../../../lib/references/loop-lane/escalation-owner-admission.md)

### The owner's standing direction

[standing direction](../../../lib/references/loop-lane/escalation-owner-direction.md#the-owners-standing-direction)

### Cross-lane PR hold

[pr hold rules](../../../lib/references/loop-lane/escalation-pr-hold-rules.md), [notes](../../../lib/references/loop-lane/escalation-pr-hold-notes.md)

### Escalation record write

[record write](../../../lib/references/loop-lane/escalation-record-write-contract.md), [launch mode](../../../lib/references/loop-lane/escalation-record-write-launch-mode.md), [harness problems & pacing](../../../lib/references/loop-lane/harness-problems.md)

### Out-of-band notification seam

[hook](../../../lib/references/loop-lane/escalation-notifications-hook.md), [routing](../../../lib/references/loop-lane/escalation-notifications-routing.md)

### 3. Capability tiers

[tiers](../../../lib/references/loop-lane/capability-tiers.md)

### Alias binding

[tiers](../../../lib/references/loop-lane/capability-aliases-tiers.md), [exclusions & gaps](../../../lib/references/loop-lane/capability-aliases-gaps.md), [independence & runtime](../../../lib/references/loop-lane/capability-aliases-windows.md)

### Rate-limit windows

[rate-limit windows](../../../lib/references/loop-lane/capability-rate-windows.md)

### 4. Loop-layer invariants

[pacing](../../../lib/references/loop-lane/invariants-pacing.md), [cycle budget](../../../lib/references/loop-lane/invariants-cycle-budget.md), [telemetry](../../../lib/references/loop-lane/invariants-telemetry-comment.md), [collision](../../../lib/references/loop-lane/invariants-telemetry-collision.md), [stalls](../../../lib/references/loop-lane/invariants-stalls-no-progress.md), [usage](../../../lib/references/loop-lane/invariants-stalls-usage-sample.md), [sandbox](../../../lib/references/loop-lane/invariants-sandbox.md), [preamble](../../../lib/references/loop-lane/invariants-preamble.md)

### 5. Consumers and launch surfaces

[consumers](../../../lib/references/loop-lane/consumers-table.md), [notes](../../../lib/references/loop-lane/consumers-notes.md)

### Permission modes

[permission modes](../../../lib/references/loop-lane/consumers-permissions.md)

### 6. Rate-limits binding

[contract](../../../lib/references/loop-lane/rate-limits-binding-contract.md), [identity](../../../lib/references/loop-lane/rate-limits-binding-identity.md), [gaps](../../../lib/references/loop-lane/rate-limits-binding-gaps.md)

### 7. Operator steering through GitHub state

[actions](../../../lib/references/loop-lane/operator-steering-actions.md), [holds & controls](../../../lib/references/loop-lane/operator-steering-confirm.md)

### Confirm then record

[confirm-then-record](../../../lib/references/loop-lane/operator-steering-confirm.md#confirm-then-record)

### 8. Scheduled reader

[scheduled reader](../../../lib/references/loop-lane/scheduled-reader.md)

### 9. Designing a new pipeline

[new pipeline](../../../lib/references/loop-lane/designing-a-pipeline.md)

### Versioning

[versioning](../../../lib/references/loop-lane/designing-a-pipeline.md#versioning)

### Output and posting contracts

[lane-output-format.md](lane-output-format.md), [posting-lanes.md](../../../lib/references/loop-lane/posting-lanes.md)
