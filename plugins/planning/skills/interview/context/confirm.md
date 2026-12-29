# Confirm and persist (Steps 3 and 4)

Read once no ready question remains, before the assumption sweep. It holds the sweep, the stop
condition, the detail of SKILL.md's register and confirmation gates, the confirmation, and Step 4.
`<plugin-root>` is the placeholder SKILL.md "Spoke paths" defines.

## Contents

- [Sweep for assumptions](#sweep-for-assumptions)
- [Step 3. The stop condition](#step-3-the-stop-condition)
- [Register gate](#register-gate)
- [Confirmation gate](#confirmation-gate)
- [Step 4. Persist](#step-4-persist)

## Sweep for assumptions

**Sweep for assumptions before Step 3.** In `auto` with a register, the `auto` Mixed path after its
residue round included, the loop ends with a fresh-context assumption sweep: once no open question is
ready, and before the register and confirmation gates, dispatch a non-fork sub-agent to inventory
undecided details, hidden defaults, contradictions, and hedged or free-text rows across the ledger,
the recommendations and any composed artifacts. It reports every finding with no severity, confidence
or blocking cut; the disposition pass filters, recording each item's outcome: a register row at the
next id from `round.sh next-id`, a stated fact, or, for a hedged row, a line in the confirmation
restate. Any `open` row it adds returns the run to Step 2, and the next sweep covers only what the
new answers changed; Step 3 is reached when a sweep adds no `open` row; under `ask_when: stop-list`
only a stop-list item becomes `open`, so one sweep is the norm. A run that asked no question skips
it, and so does `lock`; unattended, an item that is the user's decision is `blocked`. The
acceptance-criteria coverage prompt is never a sweep item. A contradiction between two answered
rows is asked under every `ask_when`, even after "wrap up", before any Brief: one question in the
question-shape title form, naming both rows and asking which holds or how they reconcile;
unattended it is `blocked`. It is asked once: a "wrap up" in reply defers it like any open row.
"Nothing to add" or "carry on" is not "wrap up". After the user says "wrap up", nothing else
opens a round: each row still `open` or `discussing` and each sweep item that would be `open` is written
`deferred`, **arbiter: USER-RESERVED**, so the confirmation lists it under "Needs your eye", and is
sent in full. Scope, item shape, disposition and the sweep-round
label: [`assumption-sweep.md`](assumption-sweep.md).

## Step 3. The stop condition

Stop when no question is left to ask: every unknown the task depends on is resolved or captured as a
named assumption, the user can state the goal in one paragraph without contradicting the
constraints, the acceptance criteria are testable, and the coverage prompt was asked and answered
("neither applies" counts) or skipped and reported unexamined ([`coverage-prompt.md`](coverage-prompt.md)).
Don't stop early on impatience, or keep asking past it. "Captured as named assumption" is no stop
for a consequential question: drive it to a decision, which may be an explicit, surfaced "defer to
post-V1", never a silent one. The stop is no consequential question left open plus the confirmation
gate, never a question count.

## Register gate

SKILL.md's third Gate, ledger only here: the Brief does not exist yet, and `--brief` requires the file.

```bash
bash "<plugin-root>/scripts/check-open-questions.sh" \
  --ledger <memory_dir>/<topic-slug>/interview-checklist.md
```

Exit 1 (a row is `open`, `discussing` or `superseded-by-plan`, or the verdict carries `stale=<n>`)
and exit 2 (ungradeable) both halt. Resolve or explicitly retire an `open` row and re-run; a
`stale=<n>` row, of any status, was not checked against the constraints its `stale::` tail names, so
revise or reconfirm it against them, export the ledger again and re-run; a `superseded-by-plan` row
leaves only on the user's reply to it, an "approve" of the approval request that listed it included
([`loop-closeout.md`](loop-closeout.md) "Superseded by plan"). Never lock over a non-zero exit. **A run that asked no
question wrote no register and skips this**: `auto` routed to synthesize-directly with no open
decision. `lock` always writes its problem row, so its register gates. The carve-out is about the absence of questions, never about which action produced it: once any question exists (asked, surfaced
mid-synthesis, or blocked unattended), the gate applies. The acceptance-criteria coverage prompt is
not a question for this purpose, and no question asked beside it or later shares that exemption.

## Confirmation gate

**Confirmation gate (`auto`):** that no question is left to ask does not end the interview on its own. Before persisting the contract or handing off, restate the shared understanding, opening with the one-line problem, and get the user's explicit confirmation that it is reached. Do not act on the interview's output until they confirm. `lock` confirms the problem with one question, registered like any row; its invocation confirms the rest (its stop-on-gap rule still applies).

**Where the one-line problem comes from.** The ledger's `## Problems` section or a register answer
that states it; with neither, say the problem is not stated, never write one of your own. With no
problem stated, the Problem part reads `Problem: not stated.` and the goal line restates the request
in your own words, never quoted. With no ledger on disk, the restatement says nothing about the
ledger, recap, gates, checks or persistence: no line on what did not run.

**The confirmation's parts, in order (`auto`).** Each only when it has a line, bold only on the part
labels, no script name or exit code, no line cut short. Each item is its one line, with no commentary; an answer shown under part 5 is not repeated under part 2:

1. **Problem**: the one-line problem, then the goal in one line with its Finish line ([`loop-closeout.md`](loop-closeout.md) "Brief template (the literal shape)").
2. **Needs your eye**: one line each, `Q<N> <topic>: <what is needed>` for each row whose answer is not a firm yes (unanswered, blocked, hedged and reopened rows, rows deferred to the user, unconfirmed commitments), then the captured assumptions with their revisit triggers.
3. **Decided**: `<topic>: <answer> (Q<N>)` for every other answered row, its topic being its row's `topic::` tag, else its title up to the first comma, colon or question mark within eight words, never the question text, its answer carrying no provenance or quotes, agent-decided rows included; then one count line for the self-answered facts, naming the ledger. The user can reopen any line by topic or `Q<N>`.
4. **Deferred**: `<topic> -> <arbiter>` for each row deferred to someone other than the user.
5. **Changed after you first saw it**: `Q<N> <topic>: <now> (changed from <was>)` for each answer whose status, question or answer changed since the first confirmation showed it.
6. **Out of scope**: every item not already an accepted answer, with where it goes (an issue, the PRD, later).
7. **Terms and ADRs**: each agreed term with its definition, and one line per `## ADR outcomes` decision (engineering), or one line when none was recorded. A new or renamed project-glossary term makes its change the first step after the interview: the glossary change, and for a rename `/docs-hygiene:rename-references <old> to <new>` (if enabled) (otherwise list the references to sweep), land as their own reviewed change before `/planning:plan` and `/work-items:decompose` (if enabled).
8. **Next**: `Next: /session-flow:workflow (if enabled) names the next step.`, or without it `Next: /planning:design, then /planning:plan.`; when the confirmation-time wayfind trigger fires ([`routing.md`](routing.md) "Bigger than you thought?"), one line before it suggests `/planning:wayfind chart`.

**ADR outcome lines.** Before the restatement, any answered system decision that weighed an alternative and has no line yet runs the Decision record step ([`loop-decision-tree.md`](loop-decision-tree.md) "Rounds", item 8) now: in attended runs under `domain_docs: auto` that is the `/architecture:adr` (if enabled) invocation, never a line offering it. Each `## ADR outcomes` line names one answered decision with its verdict,
`- Q<N> (<decision>) | record: <the "Admission test" part of /architecture:adr (if enabled) it passes>`
or `| declined: <the part it fails, or that no real alternative was weighed, or that it is about
scope or process>`, from the round's Decision record step ([`loop-decision-tree.md`](loop-decision-tree.md) "Rounds", item 8);
`- every other decision | declined: <reason>` closes the section. Where that step recorded an ADR
candidate (`domain_docs: off`, no `architecture` plugin, a handoff declined under `ask`, or an
unattended run), the line reads `| ADR candidate, not checked`. The interview never applies the test itself. The user can
overrule a verdict in the same reply ("Q12: record it"): hand the decision, its rationale and its
alternatives to `/architecture:adr` (if enabled) via the Skill tool, saying the user asked; under
`domain_docs: off` or without that plugin, record an ADR candidate in the decision's row; with no
ledger on disk, state the candidate in full in the reply.

**Recap and procedure check (`auto`).** Parts 2, 3, 4, 5 and 7 are the recap, generated from the register on disk, never from the transcript, so it survives a compaction. In this conversation, run
`bash "<plugin-root>/surface/round.sh" export-ledger --recap --ledger <memory_dir>/<topic-slug>/interview-checklist.md --out <memory_dir>/<topic-slug>/recap.md`
(ledger alone, no `--dir`) and paste `recap.md` verbatim in place of a recap of your own: one line per row and no question text, the Out of scope part placed before its Terms and ADRs section, no other
change, no paraphrase, no HTML or collapsible block. The first recap saves its rows
(`interview-checklist.last-recap.json`) and later ones compare against them, which is how Changed
after you first saw it is found, so run it only for a confirmation it is shown in. A recap over the
20,000-character restate cap exits 1 and saves nothing: send the restatement without it, naming the
gap in one line, as when the recap cannot run. A lane spoke showing the confirmation on its own
surface may keep the older form there, one line per `Q<N>`, shaped `Q<N> <status>: <question text> (<resolution>)`. Each `hedged:` row ([`loop-closeout.md`](loop-closeout.md) "Hedged flag") goes under Needs
your eye. Then run the procedure check beside the register gate, ledger only, and read its exit code and `procedure=` field as the evidence that the procedure ran, never your own account of it. The confirmation shows no Checks part: a zero exit lets it go out, and the restatement does not repeat
what the checks showed. `--engineering` (a general session drops it) fails each answered row
with no `## ADR outcomes` line (`missing=adr-outcome:Q<N>`): run the Decision record step for it
now (the `/architecture:adr` invocation in attended runs under `domain_docs: auto`, or an ADR
candidate line in unattended runs) and re-run the check:

```bash
bash "<plugin-root>/scripts/check-open-questions.sh" \
  --ledger <memory_dir>/<topic-slug>/interview-checklist.md --procedure --engineering
```

A non-zero exit halts the confirmation request; stderr names each defect (a round missing from the
register, a retired row with no resolution): fix the ledger and re-run. One exception, only on a lane
whose spoke says its restatement box offers commitment ticks: an exit 1 whose only `open` rows are
accepted questions held open by unticked commitments lets the restate go out; any other defect still
halts it, and the register gate still holds those rows until ticked. It checks only what a file can
show; not checked, and not implied by a green exit or the recap: whether the Step 1 survey grounded the questions, whether the domain was classified, whether register rows were written at ask-time rather than answer-time, and whether the ready questions were recomputed between rounds.
`/planning:audit-answers` adversarially re-validates the answers; the recap shows outcomes and the
check shows the procedure ran, and neither composes nor duplicates it. A run with no register skips both
and names neither: write parts 2 to 5 yourself from the answers the conversation states, in the
line shapes above, never a table.

**Close the restatement with an active request.** In this conversation it ends: "Confirm this, or
name the Q numbers or topics to change." (with no register: confirm or say what to change), never a
yes/no check ("Sound good?"). With a register but no Bash for the recap or procedure check, the restatement still
goes out with that gap named in one line and no hand-written recap, never replaced by setup
questions. A check that ran and exited non-zero still halts.

## Step 4. Persist

Derive `<topic-slug>` from the task or branch (kebab-case, at most 40 characters, shared with
`/planning:prd`, `/planning:design`, `/planning:plan`). The Brief (`PLAN.md`) and ledgers go in
`<memory_dir>/<topic-slug>/` (default `.work/`) per [`artifact-protocol.md`](../../../reference/artifact-protocol.md).
That slice never reaches git, so it is no durable home: durable outcomes go to the pull request body
or linked issue, an ADR, or a tracker item (`/planning:plan` closes out), and when the user asks
where to keep something, name one of those, never the slice.

**General sessions** persist a shared-understanding summary (decisions and rationale) to the slice,
or inline when the user wants no artifact; never a PLAN.md Brief. **Engineering sessions** write the
Brief section into `PLAN.md`; the Plan section stays empty for `/planning:plan`.

**`scope` action.** Never create or edit `PLAN.md`. After the register gate passes, emit a
`Scope decisions:` section in chat, one `- <question>: <answer>` line per resolved row, and keep the
ledger as the record. Each `deferred` and `blocked` row returns there as `Deferred: Q<N> <question>
(arbiter: <tag>)` or `Blocked: Q<N> <question> (arbiter: <tag>)` (arbiter per [`loop-closeout.md`](loop-closeout.md)
"Brief template (the literal shape)"); a `Blocked:` line, or a `Deferred:` tagged `USER-RESERVED`,
tells the caller to ask the user first. The caller owns where these lines land. No `--brief`
cross-check, no `/planning:plan` handoff.

**When the Brief is persisted.** On the Q&A path each answer is written to the ledger and the Brief
section the moment it locks (except `scope`), so a crash, clear or overflow loses nothing; on the
synthesize-directly path and in `lock` the Brief is a draft written here. Nothing downstream acts on
it, and nothing hands off, before the confirmation gate passes. A Brief `round.sh export-brief`
writes earlier carries `Restatement: UNCONFIRMED`, failing the cross-check with `brief=unconfirmed`
until the user confirms; a hand-written Brief carries no stamp. When the context zone worsens
([`routing.md`](routing.md) "Bigger than you thought?"), or the user or harness asks, recommend `/session-flow:workflow` (if enabled) for the next
step, never on your own context estimate. Keep the Brief terse (scope, schema, code surface).

**Cross-check the Brief once it exists.** SKILL.md's fifth Gate. Immediately after writing the Brief, run:

```bash
bash "<plugin-root>/scripts/check-open-questions.sh" \
  --ledger <memory_dir>/<topic-slug>/interview-checklist.md --procedure --brief <memory_dir>/<topic-slug>/PLAN.md
```

plus any flag the resolved lane's spoke adds to it (re-read that spoke if it is no longer in context); a non-zero exit halts. A run that writes no Brief (a general session, `scope`, an unattended run that exits without the lock) skips it. This run proves every `deferred` and `blocked` row reached `### Deferred questions` (matched on the `Q<N>` id each entry leads with) and that the Brief carries all nine template headings (TLDR, Problem, Goal, Work size, Constraints, Acceptance criteria, Captured assumptions, Out-of-scope, Deferred questions). Fix the Brief, never by retiring a row. Exit 1 with `brief=unconfirmed` clears when the user confirms the latest `restate` and the Brief is exported again. The gate reads only the stamp, so after any edit to a confirmed Brief, post a new `restate`, get a fresh Confirm and export again.

**Revise or start fresh.** On **revise**, edit the Brief in place; on **start fresh**, put a dated
scope-change note atop it saying why before rewriting. Never silently overwrite.

**Section schema.** Write the literal `## Brief` template per [`loop-closeout.md`](loop-closeout.md) "Brief template
(the literal shape)"; Problem and Work size follow [`problem-framing.md`](../../../context/problem-framing.md).
`### Acceptance criteria` stays plain bullets, tagged or not, never checkboxes ([`ears.md`](ears.md)).
Each deferred question leads with its `Q<N>` id and carries an arbiter tag: `/planning:plan` by
default, `/planning:design` for an interface-level question (a setting key, a file format another
skill reads), `USER-RESERVED` when its answer could change acceptance criteria, out-of-scope or
constraints.

**Session configuration.** At the stop boundary, recommend the model and effort for the session that
carries the work on (the downstream session; a general session's own, again): read
[`session-config.md`](session-config.md) now, before forming it.
