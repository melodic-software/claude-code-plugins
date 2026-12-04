# Routing by size and fog

Read on a wayfind handoff, a ship-it request, a worsened context zone, or a task that applies one
settled shape across a corpus. The entry gate is SKILL.md Step 1; the round-1 wayfind question,
the problems list and the scope-check line are [`question-shape.md`](question-shape.md) "Round 1"
and "Ids and the scope check". Which stage or skill the work goes to next, and why, is
`/session-flow:workflow`'s; this file keeps only the interview's own triggers.

## Bulk application work is not a decision set

**Bulk application work is not a decision set. The interview settles it once, it never executes
it.** When the task applies a settled shape across a corpus (every document in a set, every file
matching a pattern, every page of a spec), the output is the few genuinely contested decisions,
decided the normal way, plus one **execution contract** line in the session's output (the Brief's
`### Acceptance criteria`, or the shared-understanding summary) naming the per-unit close-out loop
(one unit at a time: apply, verify, close) and what *closed* means for a unit. NEVER enumerate the
per-unit applications as decision rows: the corpus's size would become the session's length.
**Tripwire:** when the candidate question count scales with the number of source units rather than
with genuine forks, collapse the per-unit rows into the loop, keep only the forks, and say what you
collapsed. This is not a wayfind signal: it hands off to execution.

## Bigger than you thought?

Wayfind has two triggers, the round-1 question ([`question-shape.md`](question-shape.md) "Wayfind in round 1") and the confirmation check below; a worsened
context zone recommends `/session-flow:workflow` (if enabled) instead:

- **Size alone: the context zone has worsened → `/session-flow:workflow` (if enabled).** The session's
  context-usage report (the zone line the module injects, or its `mcp__context-usage__status`
  tool) puts the session in a worse zone than the one it reported at entry. Use only a report the
  harness already surfaced or that tool; do not poll your own context statistics, and write no
  token or percentage figure here, because the zone thresholds belong to context-usage. No report,
  or `unknown`, is not a trigger. This recommends routing the continuation through
  `/session-flow:workflow` (if enabled; otherwise [`handoff.md`](handoff.md)), not wayfind.
- **At the confirmation: topics are left → suggest `/planning:wayfind chart`.** When the
  confirmation is written and the last round's `Later:` line was not empty, or a register row is
  `deferred` to an arbiter outside the pipeline skills (a person or team, not `/planning:design`,
  `/planning:plan` or `USER-RESERVED`), topics remain that this session cannot settle: one line
  before the confirmation's Next line names them and says `/planning:wayfind chart` would carry
  this ledger over. It is a pointer, not a question: the confirmation goes out as usual, and a
  reply asking for wayfind takes the handoff below.

On a context-zone trigger, recommend its route to the user in one short block (the trigger and its
evidence, what it would carry over); never switch on your own. After the user declines, raise it
again only when the zone worsens further.

## The handoff to wayfind

When the user accepts, the handoff carries everything this interview already holds, so nothing is
asked twice. Wayfind's chart step reads the ledger
(`<memory_dir>/<topic-slug>/interview-checklist.md`), so everything goes there before the handoff,
where a `/clear` between the two skills cannot lose it:

- answered rows: decisions so far;
- `open`, `deferred` and `blocked` rows: candidate decision items;
- the `## Constraint ledger`: the constraints the user stated;
- the `## Starting point` section: the user's starting-point disclosure from intake. When the
  ledger has none yet, write it now, one line in the user's words or a faithful paraphrase;
- the session-shorthand glossary.

The recommendation block names the ledger path, so a fresh session that runs
`/planning:wayfind chart` finds it, whether the user reaches it by `/clear` or, with
`session-flow` enabled, through `/session-flow:handoff`'s new-session delivery on the desktop app.

## Small after all: ship it

At any round boundary the user can say the work is small ("this is small, ship it"), and the
model can propose the same when the diff now looks quick to review and cheap to retry. The model's
proposal waits for the user's yes, because the remaining questions are the user's to drop.

On that yes, stop asking and close out through the normal gates; ship-it drops questions, never a
gate:

1. Move each `open` and `discussing` row to `deferred`, with the user's reply as its resolution, so the
   register gate passes without inventing an answer. Skip the assumption sweep: it exists to find
   more questions, which the user just declined; say so in the restatement, and tick the ledger's
   Step 2 exit box with `SKIPPED: ship-it`, since the `--procedure` check fails on an unchecked one.
2. **Step 3 still runs, confirmation gate included.** The yes to ship it drops the remaining
   questions; it does not confirm the shared understanding. Run the register gate and the
   `--procedure` check, restate with the register recap (the deferred rows visible in it), and get
   the user's confirmation.
3. **Step 4 as usual.** An engineering session writes the Brief: each deferred row goes under
   `### Deferred questions`, led by its `Q<N>` id, tagged **arbiter: USER-RESERVED** (the handoff
   skips `/planning:plan`, so no plan stage would resolve a `/planning:plan` tag). No later stage
   resolves these rows: the user dropped them, and the tag records that only the user re-raises
   one. The `--brief` cross-check must exit 0 before handing off. A `scope` run writes no Brief:
   it returns each deferred row as a `Deferred: Q<N> ... (arbiter: USER-RESERVED)` line in its
   `Scope decisions:` section. A general session writes the shared-understanding summary with the
   deferred rows listed.
4. Hand off by what the session produced, never to `/planning:plan`: engineering work that is not
   design-significant goes to implementation (`/implementation:implement`), design-significant
   work goes to `/planning:design` first (SKILL.md Step 5), a general session delivers its summary
   and stops, and a `scope` run returns to its caller. The handoff message lists each deferred
   row by its `Q<N>` id and question, because `/planning:plan`'s approval gate, the usual place a
   `USER-RESERVED` row comes back to the user, does not run on this path.
