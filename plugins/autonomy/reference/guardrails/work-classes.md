# Work classes

Normative leaf of the [guardrail contract](../guardrails.md): the per-class risk-property
bundles behind the matrix rows, and the promotion/demotion discipline for its promotable
cells.

## Risk-property bundles

Each class is a bundle of four risk properties: blast radius, reversibility, input
provenance, and verifiability. The bundle assigns a class, not the task's surface
description.

### `C1`: read-only

Audits, research, reports. "Read-only" scopes repository surfaces: a `C1` run performs no
repository mutation. Writes to the governed queue and tracker are permitted: work-item
filing, queue comments, and audit-trail artifacts are the class's output channel and land
on the queue's audit trail, not in the repository. Blast radius is informational only, and
there is nothing to revert; but the exfiltration surface remains, which is why the
min-isolation floor is `L2`, not `L0`. Verifiability is output-shape checking.

### `C2`: mechanical maintenance

Dependency bumps, lint/format, sync. Deterministic and trivially reversible; input
provenance is the org's own automation; verifiability is complete. Deterministic blocking
gates decide the outcome without judgment.

### `C3`: scoped change

A briefed fix or small feature. Blast radius is bounded by the brief; tests exist, so
reversal is a bounded revert; verifiability combines deterministic gates with AI review.

### `C4`: structural

Refactors, migrations, contract changes. Blast radius is cross-cutting and reversal is hard.
Its risk shows in the diff the review lanes read. It has no promotion cell of its own: a `C4`
auto-merge needs an effective-promoted `C3-auto-merge` cell, the reviewed rung's cell. A merge
authority that reads no class works differently: see [Merge
authorities that read no class](#merge-authorities-that-read-no-class).

### `C5`: untrusted-provenance

Fork PRs, external contributions, unvetted repositories, and items carrying the
`provenance: signal` label. The input provenance itself is untrusted, and it dominates every
other property. The class's min-isolation cell, `L3`, is
the floor the runner design pack's `C5`-dispatch gate cites: no `C5` item is dispatched onto
any execution surface below `L3`, and the class's merge policy never promotes. More checkers cannot earn
it: the risk is who wrote the change, and more checkers reading the same text do not reduce that.

#### Executable provenance tests

`C5` is assigned by field tests on the provider's own metadata, never by classifier judgment
alone, and never by anything recorded in the item's own body (the untrusted surface being
classified). Two surfaces carry the tests; they answer different provenance questions and do
not substitute for one another. A third trigger, the signal provenance label, marks an item
`C5` on its own. A classless item whose observed state is neither fails closed to `C5`
(below).

**Pull request: the code's provenance.** Two tests on the PR's cycle-start snapshot, either
one marking the PR `C5`, each failing closed to `C5` when its field is missing or unreadable:

- **Fork test:** the head repository is not the base (`isCrossRepository: true`, or
  `headRepositoryOwner` differing from the base owner).
- **Trust test:** `C5` unless one arm positively passes: `authorAssociation` `OWNER` or
  `MEMBER`, or the author is a structural bot (`[bot]` login suffix or provider `Bot` type)
  listed in the target repository's team-tracked, default-branch
  `babysit_loop_trusted_internal_bot_logins` (grammar, binding, and fail-closed empty set: the
  `source-control` plugin's `reference/config-resolution.md`, "the C5 trust test's one reviewed
  widening"). A listing never bypasses the fork test.

A fork PR closing an internally classified `C2`/`C3` issue is still `C5`. The class travels
with the code's provenance, not the issue it closes.

**Issue: the intake's provenance.** One trust test on the issue's cycle-start snapshot,
failing closed to `C5` when any field it needs is missing or unreadable:

- **Trust test:** `C5` unless one arm positively passes: the issue author's
  `authorAssociation` is `OWNER` or `MEMBER`, or the author is a structural bot whose login
  matches an entry in the same target repository's team-tracked, default-branch
  `babysit_loop_trusted_internal_bot_logins` list the PR trust test uses (same grammar,
  binding, and fail-closed empty set; repository-owned automation identities are never org
  `MEMBER` accounts, so without this second arm the org's own lane bots would be classified as
  untrusted on the issue surface). Neither arm positively passing, including when
  `authorAssociation` is absent or unreadable, is `C5`.

The issue test keys on the issue author only. It is not a lookup of anything in the issue's
title, body, or comments; those surfaces are attacker-writable and are evaluated as data,
never as admission input.

**Label: the signal's provenance.** An item carrying the `provenance: signal` label is `C5`,
whatever its `work-class:` label says, whatever class a routine run stamped on it, and whatever
the PR and issue tests return. The test reads the label from the provider's label set, never the
item's body. The `work-items` plugin's triage stamps the label on an item whose body carries the
autonomy signal marker; a marker anyone pasted into a body can only add the label, which tightens
handling and grants nothing. No lane removes the label; only a person with `write` does, and a
removal by anyone below `write` keeps the item held.

**Any other observed state: no readable provenance.** An item with no stamped class whose
observed state is neither a PR nor an issue has no author either test can read: a
detector-fired `temporal` item (one claiming no routine identity), such as a poll-detector
backstopping a `channel-feed` surface, or a `tracker-vcs-event` on another object, such as a
discussion or a commit comment. It fails closed to `C5`, as any test does when the field it
needs is missing. A classless item whose observed state is a PR or an issue runs that
surface's tests. Two items stay out of this rule: a `channel-feed` signal, which the
[admission policy](admission-policy.md)'s shipped surface row holds, and an item that carries
a class, such as a validated routine run.

**Composition.** The PR tests and the issue test are independent: a same-repository PR from a
trusted member closing an issue filed by an outside collaborator is `C5` on the issue and not
`C5` on the PR; a fork PR closing an internally triaged issue is `C5` on the PR regardless of
the issue author's association. The signal label is independent of both: an item carrying it
is `C5` even when every PR and issue test passes. Classification at triage and admission stamps
the bundle the tests resolve; the tests are the executable trigger, not a second opinion on a
stamped label.

## Merge authorities that read no class

A merge authority may read no class label. The pr-merge lane is one: apart from dependency-manager
change requests, it merges only a change request its own automation identity opened for exactly
one closing item, treats it as `C2`, and merges it on the verifier verdict at its head, not on any
class or promotion evidence. This marketplace defines it in `docs/conventions/pr-pipeline/README.md`,
sections "The pr-merge lane" and "Verifier verdict". `C5` stays human-merged there too: such an
authority refuses every fork change request and every change request its automation identity or
the dependency manager did not open.

The babysit unattended merge gate (`/source-control:babysit-prs`, its `--unattended` path) is
another. It reads no class; it needs its effective rung's promotion cells (rung `merge` (`C2`) the
`C2-auto-merge` cell, rung `merge-reviewed` (`C3`) every C3 cell), read by rung, never by class. The one class
label it reads is a trust hold: it refuses a change request whose linked item carries
`provenance: untrusted`, or had that label removed by a non-human (it matches any label naming
untrusted work; it does not read `provenance: signal`, so it
holds a signal item only when that item also carries `provenance: untrusted`), and it needs the
linked item vouched for by a human (written by one with write access, or given the admission
label by one in person with no body edit after). That skill's safety reference defines it, section
"Unattended Merge Path".

The babysit loop's rung partition (`/source-control:babysit-loop`, cycle step 3) is a third. It
admits a change request at a rung once that rung's promotion cells are promoted, whatever class its
item carries, none included, and holds only `C5`. Its promotion-evidence publisher credits each
autonomous merge to the cells of the rung its lane pin names, never to a class.

## Promotion and demotion

This promotion apparatus is a numeric predicate, a human-ratified flip, and automatic
fail-closed demotion. It quantifies the Boris playbook's qualitative bar that no
autonomy scales before the loop has "earned widespread trust": the trust requirement is the
playbook's, the evidence predicate over telemetry that measures it is this contract's.

Every promotable matrix cell carries a per-cell promotion trigger with one contract-fixed
shape: an **evidence predicate over queryable telemetry**. Verification outcomes recorded
per the [telemetry contract](../telemetry.md) are the evidence base.

- **The first promotion is a human-ratified knob flip; promotion after a demotion is
  automatic.** A satisfied predicate makes
  the cell eligible; a human ratifies the flip, and the flip is recorded as a reviewable
  change on the governance surface. That bound state stays the ceiling: evidence after a
  demotion can restore it, never raise it.
- **Demotion is automatic and fail-closed.** Contrary evidence lowers the cell's effective
  state immediately, without waiting for human action. The cell is promoted again from run
  evidence, with no person ratifying it again and no change to the binding: once its existing
  predicate passes again over only the evidence after the latest contrary event against it or a
  prerequisite, the publisher the operator runs records a `re-earned` event, and the evaluator
  honors it while every contrary event in the cell's epoch, its prerequisites' included, was
  both dated and first published (where recorded) at or before the `re-earned` event's `since`.
  A dependent cell needs its own `re-earned` event; its prerequisite's does not revive it.
  Only a demotion record's label and routing depend on whether its evidence can clear without a
  person: a record that clears once main is green at a later commit carries no human-gated
  label, unless its filer needs one to keep intake admission off it (the lanes App's
  `--remediate` record) or a failing check got no fix issue.
- **Promotion never overrides unanimity.** A promoted `C2`/`C3` auto-merge cell still does not
  auto-proceed on checker dissent: the promoted state is a ceiling, and dissent withholds the
  automatic transition the same way contrary evidence lowers the cell. That is the same
  mechanism, not a second one beside it. Requiring unanimous checker agreement is a
  [verification-topology](verification-topology.md) invariant, never a promotable knob; that
  leaf states what is checked at binding-validity time and what awaits the runner.

## Suggested default predicates

The predicate shape is contract-fixed; the threshold values in the table below are suggested
defaults the org binds (org-bindable values). The two subsections after the table are not
defaults and carry no bindable threshold: one fixes what may never enter a predicate at all, the
other records a candidate term as deliberately deferred.

| Cell | Suggested default predicate |
|---|---|
| `C2` auto-merge | ≥ 20 autonomous C2 completions over ≥ 14 days with 100% deterministic-gate pass and 0 human-reverted merges |
| `C3` auto-merge | ≥ 20 autonomous C2 merges over ≥ 14 days with 0 demotion events, plus ≥ 10 autonomous C3 completions with 100% deterministic-gate pass, 0 human-reverted merges, and 0 human-confirmed missed-blocking AI-review findings |
| `C3` AI review advisory → blocking | ≥ 30 advisory reviews with 0 human-confirmed missed-blocking findings |
| `C5` merge | never promotes. No merge rung reaches this cell, and no evidence predicate exists for it |

`C4` has no merge row of its own: a `C4` auto-merge needs an effective-promoted `C3-auto-merge`
cell, so the `C3` auto-merge predicate and its demotion cascade govern it. A `C4` outcome counts
as `C3` evidence for that cell, so a `C4` demotion event lowers it too.

**Demotion evidence set** (one event suffices): any post-merge gate failure, any
human-reverted merge, any verification divergence. Demotion cascades along
predicate dependencies: `C3` auto-merge is earned on the `C2` auto-merge track
record, and its automatic transition is gated on the `C3` AI-review cell being
blocking, so contrary evidence against either prerequisite demotes `C3`
auto-merge with it.

### What may never enter a predicate

**An acceptance or merge rate is never a promotion input, and it is not an efficacy signal**, in
either role, at any cell, at any threshold. The strongest statement of the point is Lenarduzzi et
al.'s finding: *"code quality turned out not to affect the acceptance of a pull request at all."*
A predicate built on acceptance would therefore promote throughput while claiming to measure
trustworthiness.

This does not touch the predicates above, and the distinction is worth stating because two of their
terms sit close to the line.

**`0 human-reverted merges` is a correctness signal, not an acceptance rate.** A revert is a human
asserting the change was wrong after it landed; an acceptance rate counts how much got merged. The
first is evidence about the work, the second about the pipeline.

**A merge count over a fixed window is a volume floor, not an acceptance rate.** The `C3` term
`≥ 20 autonomous C2 merges over ≥ 14 days` says only that enough autonomous work has landed for a
track record to exist at all. The two behave oppositely under exactly the move that makes an
acceptance metric untrustworthy: a ratio rises when its denominator shrinks, so attempting less,
or attempting only what is certain to land, raises it with no change in the work itself. A count
has no denominator to shrink. Selectivity leaves it flat, and clearing it takes absolute output.
Conjoined with the same row's `100% deterministic-gate pass`, `0 human-reverted merges`, and
`0 demotion events`, the count bounds how much evidence exists while those terms carry the
correctness claim.

Every distinct term type in the predicate table above is one of seven: completion counts, merge
counts over a fixed window, advisory-review counts, deterministic-gate pass rates, revert counts,
missed-blocking-finding counts, and demotion events. The demotion evidence set enumerates what
counts as the last of these. Each is correctness-side or volume-side by construction; none is a
ratio of accepted to attempted.

### Reviewer-burden term: deferred, with a trigger

A reviewer-burden term (how much human review effort a cell's output actually costs) is a
**candidate predicate input, deliberately not a live term.**

**Why deferred:** the term needs a denominator, and a denominator needs three things this contract
does not have: a population to divide by, a non-merge outcome signal, and a lookback window with a
demotion rule. All three are org-scale: none of them exists at the volume a single deployment
produces. Absent them, "reviewer burden" is a count with nothing to normalize against: it moves with
volume rather than with trustworthiness, and a term that moves with volume rewards a cell for
producing less, so it does not measure trustworthiness.

**Trigger to reconsider:** the volume at which all three requirements are satisfiable is reached,
and a non-merge outcome signal exists. Reaching only the volume is not the trigger.

**Standing constraint on any future tuner.** If a tuner is ever built, its signal set stays
**disjoint** from promotion evidence. Overlap is a self-dealing loop: a tuner optimizing a signal
that also promotes a cell can raise that signal to reduce the scrutiny applied to the tuner's own
output. The constraint binds whether or not the reviewer-burden term is ever activated, and it binds
the tuner's inputs, not merely its intent.
