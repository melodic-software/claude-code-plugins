# Trigger dispatch

Normative contract for signal adapters and autonomous dispatch: adapters normalize signals
from four surface classes into the governed work-item queue; one dispatch entrypoint drains
it; the executor is swappable behind the invocation-adapter seam. The contract fixes
vocabulary, obligations, and invariants; every concrete instance (which surfaces exist,
which tracker holds the queue, where the executor runs) is an org-binding outcome.

## Signal-surface classes

Four classes, all contract-active. Per-org availability is a binding outcome: a surface the
org lacks, or an entitlement gap on a surface it has, routes to the advisory path; it is
never a contract deferral.

| Class token | Surface |
|---|---|
| `tracker-vcs-event` | Tracker/VCS-host events: label applied, assignment, @-mention, PR event |
| `temporal` | Schedules and poll-fallback detectors for push-less surfaces |
| `agent-internal` | A session emits follow-up work while executing |
| `channel-feed` | Chat mention and continuous channel/data-feed monitoring |

Carried research gaps, stated in surface-class vocabulary (vendor specifics never appear
here): whether a channel-monitor may ambiently initiate work versus only
notify is UNVERIFIED; the channel-agent surfaces this class relies on are alpha/beta moving
targets; one major chat platform has no first-party trigger (UNVERIFIED-absence, re-verify
at wire time).

All three gaps are carried open as of **2026-09-06**, which is the date they were last
reviewed rather than a date any of them was closed. None is settleable from this contract:
each names an external channel surface whose vendor specifics this contract may not carry,
so the binding surface resolves them at wire time from live vendor documentation. Recheck
trigger: a wire-time binding closes a gap, or this review date passes six months without one,
in which case re-review rather than repeat the gap on this stamp's authority.

## Recorded signal attributes

Two attributes are recorded on every queued signal:

- **Initiator provenance**: `human` | `agent` | `system`. Audit data and guardrail-matrix
  input; recorded, never trusted as an isolation axis (provenance is claimable; isolation
  decisions key on the work class and surface verdicts, not on who claims to have asked).
- **Transport**: `push` | `push-lifecycle` | `poll`. Push preferred where the surface
  offers it; poll is the universal fallback via the `temporal` class. `push-lifecycle`
  carries subscription obligations: expiry tracking, renewal, and the platform's validation
  handshake. Expiry semantics are normative: every `push-lifecycle` wiring is backed by a
  `temporal` poll-detector backstop for the same surface, or the subscription-health lapse
  fail-closes by filing a human-gated alert item, so a lapsed subscription can never
  silently drop signals.

## Adapter obligations

Six class-generic obligations bind every adapter:

1. **Normalize and enqueue only.** An adapter never executes work and never bypasses the
   queue, the adapter-side face of the [one-entrypoint invariant](#dispatch), which that
   section states canonically.
2. **Idempotent dedup**, keyed on `signal.identity`. The identity is the surface-native
   unique event id where the surface issues one. The fallback identity is never a bare
   content hash: it composes source scope (surface class + origin locator) + an
   event-instance discriminator (delivery id or event timestamp) + the content hash, so two
   legitimate repeated signals with identical payloads stay distinct instances. State-based
   poll detectors that re-observe a continuing condition have no instance identity; their
   dedup retention is bounded to items still open, so the same finding may re-enqueue once its
   prior item closes (a re-detected regression is a new signal). Enforcement is not a bare
   read-then-write: concurrent at-least-once deliveries can both pass a search before either
   item exists, so the adapter uses an atomic identity-keyed create/upsert or queue-side
   uniqueness guarantee where the tracker offers one; otherwise search-before-create is
   backed by create-then-reconcile: after creating, re-search by `signal.identity` and, on
   finding an older item with the same identity, close the newer one as an audited duplicate
   (oldest wins, deterministically). A drain-side guard scoped to live duplicates completes
   the defense: the drain never claims an item whose `signal.identity` matches another
   currently-open item, while completed items are excluded from the guard so re-detections
   execute.
3. **Provenance capture and a durable raw-signal link** (`signal.raw_link`) on the item.
4. **Trace-context propagation.** The adapter injects `signal.traceparent` so the telemetry
   contract's causal tree spans trigger → CI → agent session.
5. **Admission enforcement at the seam.** Admission-policy content is owned by the guardrail
   matrix and bound on the org's security governance surface; the adapter enforces it,
   never defines it. An unadmitted signal becomes a human-gated item or an audited
   rejection, never a silent drop. An absent admission binding fail-closes: everything
   enqueues human-gated.
6. **Closed-loop acknowledgment.** Bidirectional surfaces echo the queued item reference
   back to the source (tracker comment, chat thread reply); reply-less surfaces satisfy the
   obligation through `signal.raw_link` alone.

## Work-class classification

Admission and the whole guardrail matrix key on the work class (`C1`–`C5`), so a queued item
needs one. The adapter stamps `signal.work_class` from the classification rules on the org's
security governance surface; the adapter stamps, never defines, and no repo-local
(agent-writable) surface may supply the class used for admission:

- `tracker-vcs-event` resolves through the security-bound label→class rules.
- `temporal` signals split by producer. A routine-fired temporal signal, one carrying the
  validated `signal.routine` identity of an enabled routine, whose `routines.enabled` entry
  references the emitting surface (the surface record itself may live under `triggers` and be
  reused by the routine), carries the class its bound routine definition derives
  ([routine contract](routines.md)), including woken routine runs, event or continuous feed,
  which are `temporal` regardless of wake source. A temporal poll-fallback detector emission,
  one claiming no routine identity, derives no class: it carries no stamped class, and a stamped
  `signal.work_class` (or a producer identity) on it is rejected fail-closed, as is a claimed
  identity that no enabled routine records or whose recorded surface disagrees.
- `agent-internal` items must prove protected provenance: the envelope serializes the
  emitting session's own admitted source item as `signal.parent_item`, and the admission
  seam verifies the session-to-parent association against protected dispatch data, the
  queue's own lease record of which item the emitting session was dispatched on. An
  agent-supplied URL alone proves nothing (any session could cite an unrelated low-class
  item to launder higher-risk follow-up work); an association the seam cannot verify is no
  provenance, and the item enqueues `human-gated` under the same trust hold as an unverified
  routine identity (below). Admission then resolves the verified parent's class from its own protected
  classification rather than trusting the stamped value: the effective class is the higher
  of the inherited class and the class the security-surface rules derive for the target.
- `channel-feed`, and any signal the rules cannot resolve, carries no stamped class. `signal.routine`
  identifies a routine-fired temporal run only, and the adopter's admission seam must reject the
  stamp on a detector-fired temporal signal and on every non-temporal class, so a `channel-feed`
  signal never carries a routine run. A `channel-feed` signal is held `human-gated` by the
  [admission policy](guardrails/admission-policy.md)'s shipped surface-class row.

An item with no stamped class is evaluated with the work-class axis `"*"` once the
[`C5` trust tests](guardrails/work-classes.md#executable-provenance-tests) have run, so it
matches only admission rules whose work class is `"*"`; an item those tests mark untrusted is
`C5`. The tests run on the state the item observed: a PR or an issue runs that surface's tests,
and any other observed state fails closed to `C5`, such as a detector-fired `temporal` item
backstopping a `channel-feed` surface or a `tracker-vcs-event` on a discussion. A `channel-feed`
signal is the exception, held by its surface row instead. A queued item that carries the
`provenance: signal` label is `C5` whatever class it was stamped, a routine run's included
([label test](guardrails/work-classes.md#executable-provenance-tests)).

**Authenticated run context.** Envelope fields are agent-claimable, so a temporal adapter
resolves `signal.source_surface`, `signal.raw_link`, and `signal.producer_identity` from the
platform's authenticated run context, the run identity and the workflow-file or
scheduler-unit reference that the scheduling platform itself injects, never from job arguments
or agent-writable configuration. The security binding's ratified entry pins each routine
identity to a run-permalink namespace (`run_link_prefix`) and to the platform-attested
`producer_identity`. The namespace may be repo-scoped and shared across a repo's schedules, so
it is not disjoint per entry: the prefix pins the platform-and-repo namespace, and the
`producer_identity` pins which schedule within it (producer identities are unique across
entries). Attestation is therefore both: a raw link inside the ratified prefix and a
`producer_identity` equal to the ratified value; a raw link outside the namespace, or a producer
identity that does not match, fails the identity-to-surface association check
([routine contract](routines.md)). That is a trust hold, not a class gate: the signal enqueues
`human-gated` before table evaluation, like any provenance claim the
[admission seam](guardrails/admission-policy.md) cannot verify.

## Signal envelope

Serialization is a JSON-fenced marker record on the queued item (the return-accounting
convention's marker-record precedent): the marker `<!-- autonomy:signal:v1 -->` plus one
fenced JSON block holding the record, written by the adapter at enqueue. `schema_version`
starts at `"1.0"` with additive evolution under the same reviewed-migration governance as
every contract schema. No envelope checker ships: the adopter's admission seam must enforce every
form rule and rejection this contract states. Keys:

| Key | Value |
|---|---|
| `signal.class` | surface-class token |
| `signal.transport` | `push` \| `push-lifecycle` \| `poll` |
| `signal.provenance` | `human` \| `agent` \| `system` |
| `signal.identity` | dedup identity per obligation 2 |
| `signal.raw_link` | durable absolute reference to the source event; form branched by origin. Web-origin signals carry an absolute https URL with query and fragment preserved (the telemetry contract's strip rule applies only to the work-item join key); a temporal signal from a local-scheduler surface may carry a durable local/artifact URI (absolute `file:` URI or org artifact-store locator); relative or ephemeral references conform on no branch |
| `signal.traceparent` | W3C trace context from the trigger hop |
| `signal.work_class` | optional; the stamped work class per the classification rules. Absent = evaluated with the work-class axis `"*"` after the `C5` trust tests |
| `signal.parent_item` | required when `signal.class` is `agent-internal`: canonical URL of the emitting session's admitted source item, verified against the queue's lease record |
| `signal.source_surface` | required when `signal.class` is `temporal`: the originating scheduling surface's id as recorded in the org's trigger/routine binding, the discriminator raw-link form validation branches on |
| `signal.routine` | required for a routine-fired `temporal` signal, one whose identity a `routines.enabled` entry records against the emitting surface (the surface record itself may live under `triggers` and be reused); forbidden on every non-temporal class, and absent on a detector-fired `temporal` signal. The routine identity the emitting schedule claims ([routine contract](routines.md)); a claim validated against the enablement record and the security binding's protected identity-to-surface association (one identity per surface) before any `signal.work_class` stamp. An unvalidated or mismatched claim fails the routine identity trust hold and enqueues human-gated |
| `signal.producer_identity` | required for a routine-fired `temporal` signal; `temporal`-only. The platform-attested workflow-file or scheduler-unit reference resolved from the authenticated run context; checked for equality with the ratified `producer_identity` and unique across classification entries, the discriminator that pins which schedule fired within a possibly-shared run-link namespace |

## Binding records

The rules above read the surfaces and routines an adopter records in its repo-local
[binding](binding-seam.md), in two additive sections, `triggers` and `routines`. Nothing here writes
or checks them:

| Key | Value |
|---|---|
| `triggers.surfaces`, `routines.surfaces` | object keyed by surface id. Each entry: `{"class": "<surface-class token>", "transport": "push"\|"push-lifecycle"\|"poll", "scheduler_class": "ci-cron"\|"local-scheduler", "execution_surface": "<execution-surface id>"}` |
| `triggers.drain` | `{"cadence": "<schedule expression or token>", "execution_surface": "<execution-surface id>"}` |
| `routines.enabled` | object keyed by routine identity (`<class-token>` or `<class-token>/<posture-token>`). Each entry: `{"source_surface": "<surface id>", "cadence": "<schedule expression or token>", "enabled": <bool>}`. Its `source_surface` must equal the one the security binding's protected entry gives that identity |

- `scheduler_class` is required on a `temporal` surface and allowed on no other. It selects the
  `signal.raw_link` form: `ci-cron` for a surface that issues an https run permalink,
  `local-scheduler` for one that does not, where an absolute `file:` or artifact-store URI stands in.
- A `local-scheduler` surface that uses an org artifact store also lists its URI schemes in
  `artifact_schemes`. An unlisted scheme other than `file:` and `https:` conforms on no branch.
- A surface is recorded in one section; the other references its id. The seam resolves
  `signal.source_surface` against both `surfaces` maps, and must reject an id recorded in both as
  ambiguous.

## Dispatch

Push kick where the platform offers it (an event-fired job on enqueue) plus a standing
scheduled drain as the universal fallback and catch-up net for enqueued items. The drain's
default cadence is hourly (org-bindable); the drain never re-scans a source surface, and
missed enqueues are the poll-detector backstop's job.

**One-entrypoint invariant.** Every kick funnels into the work-item queue capability's
existing autonomous drain mode via the invocation-adapter seam. The seam's race-safe lease
makes concurrent kicks harmless. **No second path from signal to execution, no second claim
path, and no second dispatch mechanism exists anywhere.** This paragraph is the invariant's
canonical statement; every sibling contract cites it rather than restating it, so its scope
cannot drift by re-wording.

**Scope.** The invariant governs the governed-queue path: any mechanism that claims a queued
work item, or that dispatches autonomous execution against one. Three consequences follow.

- A surface that reaches a repository without claiming a queued item is outside the
  invariant, not an exemption from it. An interactive session a human drives, or a lane
  that advances existing changes without claiming work items, takes no claim and so has no
  second claim path to be. It remains bound by every other guardrail its work class carries.
- A surface that does claim queued work is inside the invariant no matter how it is invoked,
  interactively, on a schedule, or from an event, and claims through this entrypoint or
  not at all.
- The boundary is a property of the surface's behavior, never of its category: a lane
  crosses in the moment it starts claiming items, and neither its name, its plugin, nor its
  prior classification grants it standing outside.

**Execution-surface attestation.** Every kick/drain wiring records its named execution
surface, but the recorded id is repo-local convenience only: the admission/executor seam
derives the actual execution-surface identity from trusted dispatch/runner context, which is
platform-attested runtime metadata matched against the per-surface identifying markers the
security binding's isolation entries declare, and verifies it against the recorded id,
consulting the actual surface's isolation verdict. A mismatch, an unattestable actual
surface, or a surface without the required isolation binding each fail-close to
human-gated; rewriting the recorded id cannot launder execution onto an unbound runner.

Concurrency and per-run item caps are guardrail-policy knobs: this contract names them
descriptively; their serialized tokens (`autonomous_concurrency`, `items_per_run`) are
owned by the admission policy on the security surface.

## Executor surface classes

Two classes, imported unchanged from the runner charter: **self-operated** CLI/SDK
executors, including SDK-embedded pull/drain daemons, and **vendor-hosted** executors. The
class caps no merge policy: merge authority comes from the work class, the evidence gates and
the repository's configured rung, not from where the executor runs. The security binding's
`executor_class` is deprecated and ignored, still accepted so existing bindings stay valid.
Other executor hosting configuration is deployment-owned per the hosting
stance: this contract fixes only the isolation floor (the
[unattended floor](guardrails/isolation-ladder.md#unattended-floor)),
credential scoping, and the queue contract.

Which host runs each local-lane stage (this machine, a local background session, or a cloud
host) is the execution-target convention (`lib/references/execution-target.md`), a setting
separate from `executor_class` that changes no merge policy.

## Constraints

- The [one-entrypoint invariant](#dispatch) and its scope boundary bind every surface this
  contract governs.
- The contract never invents an event bus and never raises domain events; the adopting
  org's own systems own event definition and raising.
- No new cost by default: paid surfaces are advisory with cost surfaced, explicit opt-in.
- Vendor and fleet names never appear in this contract's normative text; mechanisms are
  named as classes with vendor specifics in binding docs.
