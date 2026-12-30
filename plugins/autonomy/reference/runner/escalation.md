# Runner escalation

Every runner stop is a terminal state, and every non-success terminal state hands the work
back through the one governed queue. This leaf resolves the escalation UX the
[hub](../runner.md) routes here: the terminal-handoff shape, the two-family stop-criteria
taxonomy, the deterministic mapping from a stop to a severity-routed escalation item, and the
acknowledgment and re-escalation knobs. It defines only runner-new content; the inherited
escalation event classes, routing obligation, and one-channel invariant are cited from the
[guardrail escalation contract](../guardrails.md#escalation), never restated.

## Terminal handoff at launch

The launch escalation shape is terminal handoff: the runner runs each leased item to a
terminal state and never pauses mid-run for a human. Every stop resolves to exactly one
terminal outcome, carried in the structured-output envelope's `outcome` field
([envelope seam](seams.md)):

| `outcome` | Meaning |
|---|---|
| `success` | the item drained clean: gates passed, disposition applied |
| `gate-failed` | a blocking verification gate failed |
| `needs-human` | the run cannot proceed without human judgment or intervention |
| `cap-exceeded` | a turn, budget, or wall-clock cap bounded the drain before completion |

**Surface deadlines before enforcing `cap-exceeded`.** Whenever the runner enforces a wall-clock
timeout or turn cap, inject `started_at`, `deadline_at`, `budget_minutes`, and `max_turns` into
the launch prompt so the agent can pace verification cleanly rather than hitting a hidden limit
mid-work.

**Non-item harness and environment problems use the sibling defect sink, not item escalations.**
Missing scripts, broken credentials, silent tool failures, hook misbehavior, or environment
mismatches that do not belong to one work item are appended via the bundled `lib/report-harness-problem.sh` helper
(local lane-problems directory `<UTC-stamp>-<NNNN>-<lane>.json`, `loop-lane/harness-problems@1` /
`harness-problem.v1`, secret-redacted, newest-20 pruned) rather than dropped to stdout or
misfiled as backlog blockers.

**Non-success outcomes file the escalation item.** `needs-human` files a human-gated work item
on the governed queue: its class, `runner-needs-human`, is a kept control and stops for a person
whatever the reason. `cap-exceeded` and `gate-failed` file their items on the route of the lane
that owns the work, human-gated only under the
[guardrail stop rule](../guardrails.md#escalation). A second or later `cap-exceeded` stop on the same
work item, one whose earlier `runner-cap-exceeded` item the runner can see, is a kept control because
of its cost risk, so its item is filed human-gated on that route; the first follows the stop rule. Each item
carries the evidence bundle: a failure summary, the run-transcript link, the run cost, the trace link, and the
`resume_handle`. Human takeover is not a distinct API. It resumes the persisted session behind
the `resume_handle` ([session-and-resume seam](seams.md)), so the escalation item is a
resumable takeover, not a cold restart.

**The runner's own outcome: `success` never escalates.** A successful outcome completes
through the normal path, the per-item disposition ([lifecycle leaf](lifecycle.md)) and the
task-boundary return-accounting capture ([return-accounting](../return-accounting.md)), with
no runner escalation item and no acknowledgment or re-escalation obligation. Escalation is the
non-success path only; if a healthy drain filed escalation work, every clean run would generate
a false human task.

**Inherited always-firing classes are untouched by the success exception.** `untrusted-provenance`
on every `C5` item is an event class the
[guardrail escalation contract](../guardrails.md#escalation) fires unconditionally, and it
fires regardless of outcome, success included: the
runner emits it before the run completes, and the resulting item and fan-out follow that
class's own route and severity, not the runner outcome mapping. The success exception
suppresses only the runner's own outcome escalation, never an inherited class's standing
obligation.

## Stop-criteria taxonomy: two families

A stop belongs to one of two families. The family determines who detects the stop, not its
severity. Severity is resolved by the mapping below.

- **`runner-owned` (deterministic).** The runner detects these itself, without agent judgment:
  turn, budget, or wall-clock cap reached; execution error persisting after retries; model
  refusal; verification-gate failure; isolation violation. Each is an observable runner
  condition, not a signal the agent has to raise.
- **`agent-signaled` (judgment).** The executing agent raises these through the envelope's
  `stop_reason` field, because only the agent holds the context to recognize them: ambiguity
  (multiple valid interpretations), a design decision needing human judgment, a
  security/data-integrity event, an unresolvable blocker, and no-progress (a stuck loop making
  no forward movement).

**Transient-recoverable never escalates.** A transient, recoverable condition is retried with
backoff and is not a stop: a rate limit, a retryable execution error, a rescheduled run.
Only exhaustion of the retry budget converts it into a `runner-owned` execution-error stop.

## Severity resolution: the two-step mapping

Severity routing keys on the escalation *event class*. A runner outcome alone never names an
event class, and a stop reason never names its outcome, so resolution is a deterministic two
steps: stop reason to terminal outcome, then outcome to event class. Every non-success stop
traces the full path stop reason → outcome → event class → severity → route.

### Step one: stop reason to terminal outcome

| Family | Stop reason | `outcome` |
|---|---|---|
| `runner-owned` | verification-gate failure | `gate-failed` |
| `runner-owned` | turn / budget / wall-clock cap | `cap-exceeded` |
| `runner-owned` | execution error after retries | `needs-human` |
| `runner-owned` | refusal | `needs-human` |
| `runner-owned` | isolation violation | `needs-human` |
| `agent-signaled` | ambiguity | `needs-human` |
| `agent-signaled` | design decision needing human judgment | `needs-human` |
| `agent-signaled` | security/data-integrity event | `needs-human` |
| `agent-signaled` | unresolvable blocker | `needs-human` |
| `agent-signaled` | no-progress | `needs-human` |

### Step two: terminal outcome to event class

| `outcome` | Event class | Provenance |
|---|---|---|
| `gate-failed` | `gate-failure` | the [guardrail contract's](../guardrails.md#escalation) existing gate-failure class, reused, not re-minted |
| `needs-human` | `runner-needs-human` | runner-new, registered additively |
| `cap-exceeded` | `runner-cap-exceeded` | runner-new, registered additively |

`gate-failed` routes through the guardrail contract's own gate-failure event class; only
`needs-human` and `cap-exceeded` introduce new classes. The two runner classes
`runner-needs-human` and `runner-cap-exceeded` extend the escalation event-class registry
additively, alongside the guardrail contract's set. The security binding accepts route and
severity bindings for them exactly as it does for any guardrail event class, and existing
bindings validate unchanged. Their contract-default severities are `attention` and `notice`,
both org-bindable.

**Runner launch precondition.** Both runner classes' queue routes are part of the runner's
required governance: at launch the runner verifies that `runner-needs-human` and
`runner-cap-exceeded` each carry a bound `escalation_routes` entry, and fail-closes, blocking
dispatch, when either is absent, exactly as it does for an absent security binding
([topology leaf](topology.md)). Every `needs-human` and `cap-exceeded` stop maps to one of
these classes, so a runner without their routes would have no queue destination for its
handoff; a `gate-failed` stop takes the `gate-failure` class's own route. The requirement binds the RUNNER, not the binding: a binding without the runner keys
stays valid for every pre-runner surface, which is why the static checker cannot enforce this
(no binding key says a runner is enabled) and the launch gate does.

## Severity axis and notification fan-out

Every event class escalates at a severity on a three-level axis of `notice`, `attention`, and
`urgent`, which maps to org-bound notification fan-out over the single filed item. The fan-out
is notification depth on the one queue item, not a second escalation channel; the one-channel
invariant ([guardrail escalation contract](../guardrails.md#escalation)) holds.

| Severity | Fan-out |
|---|---|
| `notice` | the tracker item only |
| `attention` | tracker item + channel notification per the org route |
| `urgent` | tracker item + channel notification + a personal-push tier, org-bindable |

The tracker item is always filed; channel notification and the personal-push tier are
org-bound routes, and each leg exists only where its route is bound. An unbound leg degrades
the fan-out toward the always-filed tracker item. An org with no push adapter legitimately
binds `urgent` with the channel leg alone, and absent a bound channel adapter fan-out degrades
to tracker-item-only; degradation never drops the escalation item itself. The one rejected
shape is the inverse: a push leg bound without the channel leg beneath it, because the ladder
is cumulative and the push tier rides on top of the channel notification.

**Fan-out reaches a person only on a human-gated item.** The channel and personal-push legs
notify people, so they fire only for an item the
[guardrail stop rule](../guardrails.md#escalation) or a kept control human-gates. An item filed
on the route of the lane that owns its follow-up, such as a `gate-failure` item the stop rule
does not human-gate, gets the tracker item alone at any severity, and the owning lane's claim of
it is its acknowledgment. Its severity still orders the lane's queue and applies in full if the
item later becomes human-gated. An item no lane claims within the staleness window re-escalates
once as a new signal to intake, one severity level up: a disabled, stopped or unpolled lane then
cannot hold a failed gate unseen, and intake's own rules decide whether it stops for a person.

### Fan-out transport grounding

Neither org-bindable leg waits on a mechanism that has to be invented. Each binds to a distinct
transport surface class, and both classes have shipped first-party mechanisms today, adapters to
compose at build:

- **Channel leg: the deterministic hook-transport class.** A lifecycle-hook handler that POSTs
  the event payload to an endpoint the org configures. It fires whenever the matched lifecycle
  event fires, with no model judgment in the path, and it carries no account-tier or paired-device
  dependency. That determinism is why the ladder rests on this leg.
- **Personal-push leg: the model-discretionary push-notification surface class.** A built-in
  notification capability the agent invokes at its own discretion, reaching an operator's local
  desktop and, where a paired personal device surface is connected, that operator's phone. Both
  the discretionary invocation and the pairing dependency are why this leg rides on top of the
  channel leg and never substitutes for it.

At build, from live docs, the runner binds each class's concrete adapter and re-verifies its
behavior. This grounding fixes only which class each leg belongs to and the ladder order between them;
naming instances is the binding surface's job, not this contract's.

**Both classes shipped, dated record.** Each leg's transport class has a first-party mechanism
available today, so neither waits on a primitive that has to be invented (verified 2026-09-06,
against harness version 2.1.263). *One bound the ladder
order already reflects:* the push leg's delivery depends on an operator opt-in and is not
available everywhere the harness runs, a second reason it never substitutes for the channel leg.

- **Pointer**: when binding either leg, read the guardrail slice's
  [escalation transports record](../../skills/setup/context/guardrail-slice.md), "Harness records for the vendor-neutral leaves"
  and fetch the sections it names live.

### Contract-default severities

Fan-out is fully defined with no `escalation_severity` binding present at all: every event
class carries a contract-default severity, each an org-bindable override.

| Event class | Default severity |
|---|---|
| `gate-failure` | `attention` |
| `verification-divergence` | `attention` |
| `admission-rejection` | `notice` |
| `demotion` | `attention` |
| `structural-plan-approval` | `attention` |
| `untrusted-provenance` | `urgent` |
| `runner-needs-human` | `attention` |
| `runner-cap-exceeded` | `notice` |

The six inherited classes are owned by the [guardrail escalation contract](../guardrails.md#escalation);
their default severities are assigned here so runner fan-out is defined for every class it can
route, without requiring an org to bind one first.

### Urgent stop-reason override

Two stop reasons carry an `urgent` severity override that sits on top of the event-class
default: an **isolation violation** and a **security/data-integrity event**. Both resolve to
`needs-human` → `runner-needs-human`, whose default severity is `attention`; the override
forces the filed item to `urgent` regardless of that default. The override keys on the stop
reason, not the outcome or the event class. A `needs-human` stop from any other reason keeps
the `attention` default.

## The filed escalation item

The filed item's envelope records both the resolved event class and the originating stop
reason, so a reader recovers the full trace from the item alone: which class routed it, and
which condition raised it.

**Acknowledgment and re-escalation.** An escalation item carries an acknowledgment state. An
item on a lane's route is acknowledged when its owning lane claims it, and an unclaimed one
re-escalates to intake (see the fan-out rule above). An unacknowledged human-gated item that
goes stale re-escalates once with a one-level severity bump. An acknowledged item never
re-escalates. The bump saturates at `urgent`: an item already at
`urgent`, whether by the untrusted-provenance default or either urgent stop-reason override, still
re-escalates once, by re-notifying with a fresh `urgent` fan-out at the same severity, never by
skipping the re-escalation or minting a level above the axis. Both knobs are org-bindable: the
default staleness window is 72h, and the re-escalation cap is 1 (a single bump, never a loop).

## Deferred: mid-run interrupt

A mid-run interrupt shape, pausing the run to await human input before it reaches a terminal
state, is deferred. Its adoption trigger is evidence that kill-and-resume loses material cost
or context on real drains; until then, terminal handoff with a resumable session is the whole
escalation surface. First-party pause-and-resume mechanisms exist and are re-verified at build,
so adopting the interrupt shape later needs no change to this contract.

**Pause and resume, dated record.** First-party mechanisms for both halves exist today: a
permission-prompt pause for the pause half, and resuming a stopped run with its history for the
resume half. *A distinction the interrupt shape must keep:* only the permission-prompt path is a
pause awaiting a human mid-run; resuming a completed or stopped run is a different mechanism, and
the two are not interchangeable.

- **Pointer**: when adopting the interrupt shape, read the guardrail slice's
  [pause and resume record](../../skills/setup/context/guardrail-slice.md), "Harness records for the vendor-neutral leaves"
  and fetch the sections it names live.

## Escalation telemetry

No standard telemetry signal for "an agent escalated to a human" exists, so escalation events
ride the [telemetry contract's](../telemetry.md) governed custom-namespace mechanism under the
work-item join attribute. That contract defines no escalation token: this leaf's exact namespace
token is added at build under that contract's `autonomy.*` prefix and governance, not pinned here.
A standard escalation signal is noted as a candidate upstream contribution when the relevant conventions mature.

**Absence, dated record.** *Claim:* no standard signal for an agent escalating to a human exists
upstream. *Basis:* the published attribute registry of the upstream semantic conventions,
enumerated at the namespace index and then attribute by attribute in the four groups that would
carry it: the generative-AI, CI/CD, version-control, and model-context-protocol namespaces. None
carries an approval, escalation, handoff, or human-review attribute, and the registry publishes
no events sub-registry to enumerate. The nearest match is a client-side elicitation method name,
which requests user input rather than recording an escalation. *Verified:* 2026-09-06 against
release v1.44.0. *Recheck trigger:* an upstream release adds an approval, human-review, or
human-in-the-loop attribute to the generative-AI or CI/CD group, or an events sub-registry
appears.

## Research gaps carried

The following are unresolved at design time and carried openly rather than closed by assumption.
All four are carried open as of **2026-09-06**, which is the date they were last reviewed rather
than a date any was closed. Each names an external surface whose vendor specifics this contract
may not carry, so the bind-at-build instruction on each is where it gets settled. Recheck
trigger: a build binding closes a gap, or this review date passes six months without one, in
which case re-review rather than repeat a gap on this stamp's authority.

- CI-action-class failure-reporting specifics, whether a failure surfaces as a comment, a
  check result, or a job failure, are UNVERIFIED; bind the exact reporting surface at build
  from live docs.
- Cross-vendor agent-needs-human signaling, the agent-protocol and agent-instruction-file
  guidance for how an agent raises a needs-human stop across surfaces, is UNVERIFIED; bind at
  build.
- Managed-agent event names drift between the stream surface and the webhook surface; bind the
  exact event names at build from live docs rather than pinning them here.
- No maintained, credible approval-as-a-service precedent exists; a deprecated approval SDK is
  not living precedent.
