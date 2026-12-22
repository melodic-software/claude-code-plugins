# Dispatch contract: the parent's side

## Contents

- [The orchestration boundary](#the-orchestration-boundary)
- [Discipline liveness: why a token at all](#discipline-liveness-why-a-token-at-all)
- [The acceptance gate: why it grades the slice path, not the payload](#the-acceptance-gate-why-it-grades-the-slice-path-not-the-payload)
- [The coverage ledger is graded separately, and its freshness is not bound](#the-coverage-ledger-is-graded-separately-and-its-freshness-is-not-bound)
- [The restatement and eligibility checks](#the-restatement-and-eligibility-checks)
- [Recovery ladder](#recovery-ladder)
- [Truncation](#truncation)
- [What dispatch does and does not buy](#what-dispatch-does-and-does-not-buy)
- [Topic caveats for a dispatched run](#topic-caveats-for-a-dispatched-run)

`SKILL.md` carries the routing mandate. This file carries what the **parent** owes around a
dispatched run **that is specific to research**, and why each obligation exists. The agent's own side
is [`../../../agents/researcher.md`](../../../agents/researcher.md).

Everything the parent owes that is **identical for exploration and research** is stated once in
[`../../../reference/parent-contract.md`](../../../reference/parent-contract.md) and
[`../../../reference/parent-contract-verification.md`](../../../reference/parent-contract-verification.md):
the envelope's six shared fields as a literal template, the pre-dispatch baseline in both shell forms,
what is and is not documented about argument substitution on the preload path, why the gate ships no
permission grant and what to do when it cannot run, and the resume-before-discard ordering.
Research also writes `Source breadth:`, `Research config:` and `Evidence use:` on that same
template. This file does not restate the shared six.

## The orchestration boundary

Dispatch moves the reading off the orchestrator's context window. It does not move the *judgment*
that surrounds the reading, and the failures worth guarding against are all at that boundary.

**The parent owns the pre-dispatch envelope**: everything that must be resolved in main context
before the agent starts, because the agent cannot resolve it once started:

The literal envelope template is in the parent contract. All six shared fields are owed; research
also owes `Source breadth:`, `Research config:` and `Evidence use:`. This table says why each is
the parent's to supply.

| Field | Why the agent cannot supply it |
|---|---|
| Resolved topic | A non-fork subagent sees no conversation to infer from, and the topic does not reach a preloaded body by argument substitution, so the agent must not rely on seeing an unfilled slot after `Research the following topic:`. Silence there is a missing topic, not an empty one |
| Reason the topic is being researched, meaning the decision it feeds and who the output is for | Same blindness as the topic, with a worse failure mode: a missing topic is silence the agent can report, while a missing reason is invisible. The agent researches the topic as written, returns something well-formed, and neither side learns it answered the wrong question. Intent is what decides which of several defensible readings of a topic is the one wanted |
| Memory-slice path | Resolved by the parent per the lifecycle artifact protocol |
| Memory root | **Not derivable from the slice path.** On a fan-out the slice is a sub-slice, and no one can tell from the path alone which ancestor is the configured root, but the root is where the self-ignoring `.gitignore` guard belongs. It is owed as its own labeled line. It is also the one field whose absence is **degradable**: the agent derives, flags in `open_questions`, and continues, rather than stopping |
| Budget | How much depth was authorized is the caller's decision, never the worker's. Carried on two lines: `Budget:` for depth, as a word from the parent contract's `Budget:` vocabulary, and optional `Turn budget:` when the parent wants a narrower gathering turn limit below `maxTurns` (absent, there is no gathering cutoff beyond the worker's `maxTurns` runaway backstop) |
| Source breadth | The caller effort that scales the phase table. The worker cannot read it reliably from its own `${CLAUDE_EFFORT}` (parent contract, "`${CLAUDE_EFFORT}` in a preloaded skill is the session's level"), so the parent writes this line from its own load |
| Evidence use | Only the parent knows where the answer goes. `publish` when it will be quoted outside this session (a pull-request review reply, an issue, a design document, a message to a third party), else `internal`. Degradable: absent, the worker records `internal` and says so. The worker copies the value into the index as `evidence_use:`, because the verifier holds no envelope, and the parent passes the same value to the applicability gate as `--expect-evidence-use`, so an index that dropped it fails rather than grading under the weaker rules |
| Research config | The corroborator floor and recency windows resolve from `userConfig`, which substitutes only into the parent's skill load. Degradable: absent, the worker resolves them from the repository file and the defaults. The parent passes the same corroborator count to the verifier as `Corroborators:` |
| Capability flags | Whether nested spawning is available is a session property the parent probed. It is the only flag, because the agent's own **write** capability is not probeable before dispatch, and the parent's `mkdir`/baseline proves only that the parent can write there. That question is answered afterwards by `persistence:` in the payload |

The agent **refuses to guess** any of these rather than inventing one, memory root excepted above,
so an unresolved envelope surfaces as a failed dispatch instead of a confident answer to a question
nobody asked. That refusal is the reason the envelope is safe to make mandatory.

**The parent owns the post-dispatch boundary**: the acceptance gate below, and then four obligations,
none delegable (the gate runs first: every one of them acts on an artifact, so all four are worthless
against a run that produced none):

1. **Re-surface `open_questions`.** `AskUserQuestion` is filtered out of every non-fork subagent, so
   the agent returns questions as text. The record for that harness behavior is
   [`../../../reference/parent-contract-verification.md`](../../../reference/parent-contract-verification.md),
   "Harness facts the dispatch design rests on". If the parent does not surface them, the anti-pattern the
   skill guards against, silent downstream resolution, happens anyway, one level up.
2. **Dispatch the sibling verifier** for the outcome-gate rows the producer may not self-grade.
   Sibling, not child: independence is a property of *context provenance*, not of spawn parentage. A
   verifier that reads the artifact off disk has never seen the producing context, whoever spawned
   it, which is why nested spawning stays an optimization here rather than a correctness
   prerequisite. The verifier is `discovery:research-verifier`, a read-only definition with no
   `Write`, `Edit` or `Bash`; the copyable dispatch block sits after the acceptance gate in
   `SKILL.md`.

   **Skipping it is allowed on the cost path, and the skip is recorded.** Write
   `verification: skipped (cost)` into the index frontmatter. A later reader then knows no verifier
   ran, which `pending` cannot tell them.

   **Brief the verifier on every row the gate's Owner column marks verifier, by number** (currently
   rows 4, 7, 12 and 14), whatever the payload's `verification_request.criterion` string names. A
   verifier asked only about corroboration and confidence re-fetches the quotes and never asks
   whether the claim follows from them.

   **Brief it on applicability too.** Under row 12 the verifier runs the era and scenario checks on
   every cited source: does the source's product line and version range, as the page itself shows
   them, match the header's `published:` and `applies_to:`, and does the source describe the
   claim's specific situation or only the general mechanism. When the index records
   `evidence_use: publish`, say so in the brief: the verifier then grades every cited source for
   applicability rather than quote presence, and checks that the answer quotes only `current`
   sources as support. A quote found at its link answers neither question.

   **Brief it on the dating method.** Where a source's `published:` was derived rather than printed
   on the page, the header's `dated_by:` names the method, and the verifier grades that recorded
   method: it re-derives `published:` with that method, never another one. The per-family methods
   and a serve-time header's exclusion are in
   [`artifact-shape.md`](artifact-shape.md), "Dating an undated living doc".

   **Scale it to the evidence use.** Under `Evidence use: internal`, the verifier grades rows 4, 7
   and 12 only for the claims a stated decision cites: the claim IDs the decision this research
   feeds (the envelope's `Reason:`) rests on. Name them on one prompt line:

   ```text
   Claims: <id>[, <id>…]
   ```

   Row 14 is still graded in full. An absent or empty `Claims:` line grades every accepted claim.
   No rework round runs under `internal`: a FAIL row is recorded as a Gap or Conflicts entry,
   lowering `accepted:` to match (criterion 14), or left as the named `verification: fail rows`
   value, and the result is presented with that caveat, the same bound `Budget: low` takes. Record
   the graded IDs in the index's outcome-gate result, so a later reader knows which claims a
   `pass` covers. Under `publish` the verifier grades every accepted claim and the full loop runs:
   one rework round and one re-verify ("Effort, source breadth" in `SKILL.md`).

   **The verification level.** `SKILL.md` resolves it before this dispatch. `standard` is this
   section. Under `light`, and `off`, which acts as `light` here, dispatch no verifier and write
   `verification: skipped (<level>)` ([`../../../reference/parent-contract-verification.md`](../../../reference/parent-contract-verification.md),
   "The sibling verifier, stated once"). `strict` rules out `skipped (cost)` and grades as `publish` does at every evidence use and
   budget: no `Claims:` line, and a FAIL row gets its one rework round and one re-verify, even at
   `Budget: low` or under `internal`.

   **Brief it on restatements.** Row 12 reaches every place the artifact restates an accepted
   claim: the Summary, the Settled list and the rest of the handoff, catalog and table cells, and
   sidecar abstracts. The restatement check ("The restatement and eligibility checks" below)
   exits 0 before the verifier is dispatched, so the verifier grades meaning, not labels: whether a
   pointer cites the right claim for what the line says.

   **Hand it full copies of the pages its fetch cut short.** The verifier has no `Bash`, by design,
   so it cannot run the docs lookup itself. When its `problems:` names a `truncated primary: <url>`,
   save that page into a `scratch-snapshots` directory inside the slice. An upstream docs page goes
   through the lookup's verification read: run this plugin's
   [`docs-raw.sh`](../../../scripts/docs-raw.sh) as `bash "<path>/docs-raw.sh" '<url>'` and, when it
   prints `kind=map`, again with the ids of the cited sections after the URL. The URL came from a
   web page, so it is data: percent-encode any `'` in it as `%27` before it goes inside the single
   quotes, per "The URL is data" in [`discipline-protocols.md`](discipline-protocols.md). It runs
   `fetch-docs.sh --cache --max-age 0`, so it asks the server every time, and prints raw bytes,
   never a summary or note (section 6 of
   [`../../../reference/docs-lookup-procedure.md`](../../../reference/docs-lookup-procedure.md)).
   Write its standard output to a file in `scratch-snapshots`. A page it reports `state=unread`
   stays a gap in the verdict. Any other artifact (a PDF, a source archive) takes the
   recipe under "A size failure is the same trigger" in [`discipline-protocols.md`](discipline-protocols.md), with
   `<scratch>` set to `scratch-snapshots`; create that directory first, because the recipe's
   `mktemp -d` makes only the final path component. The docs lookup is rung 1 of the
   [upstream-drift read ladder](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/upstream-drift/README.md#the-rungs),
   which owns the raw-markdown channel. Then dispatch a fresh verifier with one more prompt line per
   page:

   ```text
   Snapshots: <url> -> <absolute path of the saved copy>
   ```

   The slice sits under the checkout, so the verifier's `Read` reaches the copy without a
   permission prompt; a copy saved outside the session's working directories makes every graded
   read wait on one, and a mode that denies prompts turns it into an unread snapshot. Delete `scratch-snapshots` once the verdict is written back,
   per the scratch rule in
   [`../../../reference/parent-contract.md`](../../../reference/parent-contract.md).

   - **Pointer**: when choosing where a snapshot goes, fetch
     [Working directories](https://code.claude.com/docs/en/permissions#working-directories),
     [permission modes](https://code.claude.com/docs/en/permissions#permission-modes) and the
     tools reference's
     [WebFetch tool behavior](https://code.claude.com/docs/en/tools-reference#webfetch-tool-behavior)
     live.
3. **Apply project fit.** The consuming project's conventions and stated direction live with the
   parent; a fresh worker has no access to them.
4. **Write both results back into the artifact.** This is the obligation easiest to drop, and
   dropping it silently negates the artifact's central promise, that a fresh session can resume
   reading the artifact alone. The producer returns `verification: pending` *because it may not
   self-grade*, not because the question is permanently open; a parent that verifies and then leaves
   the index saying `pending` has produced an artifact that permanently understates what is known,
   and a later reader cannot tell an unverified run from a verified one whose result went unrecorded.

   Concretely, once the sibling verifier returns and project fit is applied, the parent updates the
   index's outcome-gate result: the frontmatter's `verification: pending` becomes the verifier's
   `verification_line` (its values are in `artifact-shape.md`; the shared write-back shape and
   what to write when no verifier can be dispatched are in
   [`../../../reference/parent-contract-verification.md`](../../../reference/parent-contract-verification.md),
   "The sibling verifier, stated once"), the verifier
   rows carry pass or the criterion that failed, and project fit is recorded as its own finding
   against the consuming project's conventions. A FAIL on a verifier row sends the run back to the
   phase that row names, the gate's own routing, rather than shipping an artifact annotated with
   its own failure. At `Budget: low` it does not: the bound is stated once, in `SKILL.md`
   ("Effort, source breadth").

   The verifier writes nothing itself. It never saw the run, it holds no envelope, and giving a
   second worker write access to the same slice reintroduces exactly the one-writer-per-slice problem
   the sub-slice rule exists to prevent. It returns a verdict; the parent persists it.

## Discipline liveness: why a token at all

We never count on the harness to fail a dispatch, or to tell the agent, when a `skills:` entry does not load. The record for that harness behavior is
[`../../../reference/parent-contract-verification.md`](../../../reference/parent-contract-verification.md),
"Harness facts the dispatch design rests on". The resulting run has no disciplines, no phase
structure, and no gate, and it still writes an artifact, still returns a payload, and still reports
`coverage: complete`. At every check this design builds, that failure is indistinguishable from
success.

So the skill file carries a token, the agent echoes it verbatim, and **the parent discards any
run whose `preload_token` is missing or mismatched**. Not downgrade, not warn, not accept-with-a-note:
the artifact of an undisciplined run is worse than no artifact, because it will be read as though the
discipline ran.

The token lives in `SKILL.md` and nowhere in the agent definition. An agent that never received the
skill has no way to produce it. That is **file-identity** evidence: the discipline body reached the
agent by some route.

It is **not** preload evidence. The disk fallback Reads this same file, so a recovered agent echoes
the same token a preloaded agent would. Provenance is the structured `preload: fired | fallback`
field. The parent grades that field and does not infer `fired` from a matching token. `fallback` is
the accepted recovery, not a discard. A missing or unrecognized `preload:` field is an out-of-date
agent definition, the same class as a missing `topic_as_received`.

## The acceptance gate: why it grades the slice path, not the payload

`SKILL.md` carries the gate's steps. This is why each is shaped the way it is.

The failure it catches is a dispatched agent returning `status: complete` with a mid-stream narration
line as its whole payload: no `preload_token`, no summary, no artifact path. Nothing in that shape is
explore-specific. A researcher that dies mid-Phase-2 returns the same way, and the sections above
already say the parent must discard such a run; the gate is the mechanical way to notice.

A check that resolves its input from `artifact:` cannot see that failure, because the payload it would
read the path from is the thing that is broken. The parent already holds the answer: it resolved the
memory-slice path itself, before dispatch, and put it in the dispatch prompt. Grading against **its
own** path is what makes the check independent of every return-path defect. That is only true if the
parent still *has* the path when the gate runs, and at exactly that moment a payload with an
`artifact:` field is the nearer input. So the slice path is carried across the dispatch deliberately,
as the gate's input.

The same reasoning demotes `--expect-sidecars` and `--expect-index` to cross-checks: they compare one
of the payload's self-reported values against what the artifact says, which is worth having, since a
disagreement means one of them is wrong, but it is a claim grading a claim. The exit status without
them is the authoritative verdict.

**One gate serves both skills because the on-disk shape is one shape.** `artifact-shape.md` is explicit
that the index shape, the section-keyed sidecar filenames, the sub-slice rule, and both placement rules
are identical for exploration; what differs is the sidecar YAML **header**: tiers and publishing pools
here, `verified: read | ran | grep | inferred` there. The gate never opens a header. `--index-name` is
therefore the whole difference between the two invocations, and it is required rather than defaulted:
a silent `EXPLORE.md` default would grade a research slice against the wrong family and, in a slice
that also holds an exploration, could report a research dispatch that wrote nothing as usable.

**Where the two dispatches genuinely diverge is the fan-out.** `SKILL.md` sanctions a parent that
assigns N sub-slices up front and then *synthesizes* the slice-root `RESEARCH.md` from their indexes.
The gate grades exactly the path it is given and never scans, so that end state, a root index plus
sub-slice indexes, confuses nothing: each invocation names which artifact it is asking about. The
obligation is the parent's, not the script's. Grade each run against the sub-slice it was assigned,
and grade before synthesis. A slice-root invocation grades only the synthesized index, never any
dispatched run.

**The synthesis is itself unverified, so it goes to a fresh verifier for every verifier-owned row** (currently rows 4, 7, 12 and 14)
before it is surfaced, briefed by number like any other verifier dispatch. A claim the synthesis
carries from a sub-slice keeps that sub-slice's corroboration and confidence verdicts only if the
sub-slice accepted it; one the sub-slice listed under Gaps or left unresolved in Conflicts is not
accepted in the synthesis either. Every `qualifiers:` entry and scope limit a sub-slice recorded
stays attached wherever the synthesized index uses that claim, and a claim the synthesis adds that
no sub-slice accepted, such as a cross-topic conclusion, gets rows 4, 7 and 12 in full or is filed
as a Gap.
Row 14 counts the synthesized index's own accepted claims, so a root built from topics that
accepted nothing records `accepted: 0` and opens its Summary with
`Inconclusive: no claim accepted.` Any failure sends the synthesis back for rewriting, not the
sub-slice for re-dispatch.

**A slice-root synthesis that adds no claims and cites by ID needs no verifier.** When the
slice-root index writes no claim of its own (no `RESEARCH-*.md` sidecar at the root, or only
`claims: []`) and cites each sub-slice claim by its `id:` with that claim's label, every claim it
carries already has its sub-slice's verdict, so neither row 4 nor row 7 has anything of the
root's own to grade. Two things are left. Row 14 is the root's own: its `accepted:` count and, at zero, its
Summary are written by the synthesis, not inherited. Its pointers are the other: a Settled line
that drops a `HIGH (single source)` label, or widens a claim with a sweep word, is the drift row 12
exists to catch. A script covers the pointers. Run the restatement check on the root with one
`--sub-slice` per sub-slice:

```bash
"<plugin-root>/scripts/check-restatement-labels.py" <slice root> --sub-slice <sub-slice> [--sub-slice <sub-slice>]...
```

It takes each sub-slice's declared IDs and labels, reads only the root's own index and sidecars
for lines, and fails a root pointer that drops its claim's label or carries a sweep word, and a
root sidecar line that cites a claim without its verbatim quote. Each researcher numbers its claims
alone, so two sub-slices may declare the same ID: the check namespaces each sub-slice's IDs by its
directory name. A root pointer written `<sub-slice>/X2` names that sub-slice's claim, and a bare
`X2` names every claim declaring it, so its line carries each one's label. Without
`--sub-slice` it would find no ID to look for at a `claims: []` root and pass without reading a
pointer, and it exits 2 at a root with no sidecar, so the flag is not optional here. Cite its exit
status as acceptance-gate step 5 for the root; the eligibility check has no claim of the root's to
read and is not run there. Then grade row 14 on the root by the verifier's own rule
([`../../../agents/research-verifier.md`](../../../agents/research-verifier.md), the paragraph that
opens "Rows 4, 7 and 12 hold vacuously"): count the distinct sub-slice claims the root's index
carries that their sub-slice accepted, one per `<sub-slice>/<id>`, so a bare ID two sub-slices
share counts once for each sub-slice that accepted its claim, and compare with the root's `accepted:`; at zero, the
Summary opens with `Inconclusive: no claim accepted.` A missing field, a different number or a
zero that reads as an answer sends the synthesis back for rewriting. Once row 14 passes, act on
the exit status. On exit 0, write `verification: skipped (cost)` into the root index,
dispatch no verifier, and say in its outcome-gate result that the root adds no claims, that the
restatement check over its sub-slices passed, and that its accepted count matched. A non-zero
exit sends the synthesis back for rewriting, like any failure above. A root that
adds one claim, a cross-topic conclusion included, takes the verifier on every verifier-owned row
too, and takes the same `--sub-slice` run as its step 5, so its own claims and its pointers to
sub-slice claims are both checked before the verifier is dispatched. When that run exits 2
because one of the root's own claims reuses a sub-slice's ID, the root renumbers that claim and
reruns the `--sub-slice` check.

## The coverage ledger is graded separately, and its freshness is not bound

Outcome-gate criterion 11 already makes the *run* cite `check-coverage-complete.sh`'s exit status
rather than its own reading of the table. `coverage: complete` in the payload is that self-grade
traveling one level up, and it inherits the whole problem the criterion exists for: the context
grading the ledger is the context that wants to be finished. Re-running the script parent-side costs
one command and is the only step in this gate that grades the discipline's central bookkeeping rather
than the artifact's existence.

It stays a **separate script**, composed by the skill, rather than a flag on the artifact gate. The
artifact gate is shape-agnostic, grading an index and its sidecars for either family, and the
ledger belongs to exactly one caller. Folding a `--ledger` flag in would put research's file into the
half of the pair that is deliberately family-neutral.

**`check-source-applicability.py` is separate for the same reason.** The artifact gate never opens
a header, and the research sidecar header is research's alone. The applicability script is the one
check here that reads it, and `applicability: pass` in the payload is criterion 13's self-grade,
re-run parent-side like the ledger. It ships as Python only; where `python3` does not resolve, run
it as `python` from a lane that can, and a lane that can run neither halts. An engine artifact is
graded on the header it wrote; [deep-tier.md](deep-tier.md) owns the post-dispatch boundary,
including what happens when that grading fails.

Two limits are worth stating rather than discovering:

- **`--newer-than` binds the index, not the ledger.** The artifact gate never looks at
  `research-checklist.md`, so a ledger an earlier run left in the slice is not caught by the freshness
  check that catches a stale index.
- **The ledger gate reads marks, not provenance.** It grades the table in front of it and has no
  notion of which run wrote it.

Together those mean a re-dispatch into a dirty slice can be graded against a *dead* run's marks,
narrowly but really: Phase 0 rewrites the ledger before any query, so the window is a re-dispatch
whose new run recorded the corpus as unbounded (and therefore wrote no ledger) while the previous
run's marked one is still sitting there. Hence the ladder's first move on a discard.

## The restatement and eligibility checks

Two scripts check, at write time, the format and calibration rules a verifier would otherwise
fail by hand: label, sweep-word, sidecar-quote and abstract-mirror drift in restatements (row 12), single-source
flag eligibility (row 4), and the tier mix behind `HIGH` (row 7). Each runs on the directory of
the index, as one plain command:

```bash
"<plugin-root>/scripts/check-restatement-labels.py" <that index's directory>
"<plugin-root>/scripts/check-claim-eligibility.py" <that index's directory>
```

The rules they check are in [`artifact-shape.md`](artifact-shape.md): "Restatements cite; they do
not restate", and the `claim_kind:` and `source_owner:` paragraph under the sidecar header. Both
read exit status the same way: **0** pass; **1** a violation, one stderr line per line or claim
at fault; **2** ungradeable (a header the parser cannot read, an `id:` outside the claim-ID grammar,
a claim with an `id:` and no `claim:` text (the restatement check), one ID declared twice, or a
usage error). Both 1 and 2 are FAILs.

**They fail closed at the researcher.** The researcher runs both before hand-back, fixes each
reported line or claim (shrinking a restatement to a pointer in the index or to the verbatim quote
in a sidecar, lowering a confidence, or splitting a content claim from a behavior claim), and
re-runs until both exit 0. A label or a flag fixed there
never reaches a verifier.

**The parent re-runs them as acceptance-gate step 5**, after the source-applicability check and
before the verifier is dispatched, for the same reason it re-runs the ledger and applicability
scripts: the payload's word is the run's self-grade. Cite each exit status. A non-zero exit, or an
invocation that is denied, declined or cannot find an interpreter, halts like any gate step and
takes the recovery ladder below: resume the researcher with the reported lines. Like the
applicability checker they ship as Python only: where `python3` does not resolve, run them with
`python`.

## Recovery ladder

Take these in order. A non-zero exit is never a reason to proceed and note it later.

**Exit 2: ungradeable.** A parent-envelope problem, not a worker problem: the slice path was wrong
or never created, or the baseline it named is missing. Fix the envelope and re-run the gate.
Re-dispatching first pays for a whole research run again to answer a question the parent could have
answered itself.

**Exit 1 with `persistence: by-value`: the parent writes the slice. Take this rung before the resume
rung, because the payload has already told you why the disk is empty.** The agent finished and its
environment refused every write. Neither of the rungs below helps: a resume asks a worker to redo the
one thing it just proved it cannot do, and a re-dispatch pays for every phase again to reproduce the
same refusal, the most expensive way to learn nothing.

So the parent does the writing, which it can: this is the checkout-not-process boundary
[`../../../reference/parent-contract.md`](../../../reference/parent-contract.md) ("Persistence by value")
draws:

1. **Check every filename before writing anything.** The payload carries `RESEARCH.md`, every
   sidecar with its machine-readable header, and, when the run wrote one, `research-checklist.md`,
   each introduced by a filename. This is the only place in the contract where a name the *worker*
   produced becomes a write the *parent* performs, at the parent's wider permission, and the worker
   that produced it spent its whole run ingesting untrusted third-party pages. Accept exactly
   `RESEARCH.md`, `research-checklist.md`, and `RESEARCH-<section>.md`
   (`^RESEARCH-[A-Za-z0-9_-]+\.md$`), each a bare filename. Reject anything carrying a directory
   separator, a `..` segment, a leading `/`, or any other shape, as a **failed dispatch**, the same
   as a payload returning findings instead of bodies. Confirm the resolved path of every write still
   sits directly inside the destination directory.
2. **Write into the memory-slice path the parent resolved before dispatch**, the same path it fed
   the gate, which on a fan-out is the sub-slice that topic was assigned rather than the slice root.
   The payload's `artifact:` value is the destination the agent *names*, never the anchor.
3. **Re-run the identical checks: the artifact gate and the source-applicability gate always, and
   the coverage-ledger gate whenever a ledger was owed.** Do not hand-inspect the directory instead; the whole reason this rung is safe
   is that the artifact ends up graded by the same checks as every other run. Freshness needs no
   special handling: the parent writes after its own `touch`, so the index is strictly newer than
   the baseline. The slice was empty, so the stale-ledger window this ladder's discard rung exists
   to close does not open here.

   **A run that recorded the corpus as unbounded wrote no ledger, and none is owed on this path
   either.** The standing rule is unchanged, that no ledger on disk is correct *only* when the artifact
   records the corpus as unbounded, so check the recovered index for that record, exactly as you
   would for a run that wrote its own slice. Running the ledger gate anyway against a file nobody
   was supposed to write exits 2, which is a FAIL, and would halt a complete run on a check that
   never applied to it. A bounded corpus with no ledger body in the payload is still a Phase 0 that
   never ran, whatever the payload says.
4. Proceed only when every check that applied comes back 0. A non-zero re-run drops through to the
   rungs below. The exception is to the halt, never to the gate, and `persistence: by-value` grades
   nothing on its own.

**A by-value payload that returns findings instead of artifact bodies is a failed dispatch, not a
fallback.** The value of the third outcome is *routing*: it tells the parent which recovery to take.
It is not an acceptance value. An index body written back must carry
`Run status: complete` or no marker; one still marked `Run status: in progress` fails the gate and
is a failed dispatch. Letting the gate grade a claim the agent makes about its own research, in
place of the artifact and the ledger, is the Tier-3 laundering the discipline forbids, arriving
through the recovery path instead of the front door. Why the mode exists and where its boundary
sits: [`../../../reference/parent-contract.md`](../../../reference/parent-contract.md) ("Persistence by value").

**Exit 1 with the agent still live: resume it; do not re-dispatch it.** A resume costs one message; a
re-dispatch pays all the phases over again. Address the agent by its **agent ID**, not by name, and ask
for the return payload block alone rather than restating the task. If the artifact set is on disk and
only the payload was malformed, the artifact is the source of truth. Read the index for the pointer,
and still dispatch the sibling verifier. If the payload comes back naming a refused write, you are on
the by-value rung above, not this one. What the harness actually guarantees about a resume, verified
against the official sub-agents page and quoted there, is written down once in
[`../../explore/reference/dispatch.md`](../../explore/reference/dispatch.md)
("What the harness actually guarantees about a resume"); it applies unchanged to `discovery:researcher`,
which is a custom subagent like `discovery:explorer`. It is pointed at rather than restated so the two
copies cannot drift apart on a harness change.

**A refused resume, or exit 1 again after one: discard and re-dispatch with the same envelope, and
clear the slice first** (or assign the re-dispatch a fresh sub-slice). This rung is research-specific
and it is the one worth remembering: a discarded run's `research-checklist.md` survives the discard,
the artifact gate's freshness check does not cover it, and a replacement run that finds the corpus
unbounded writes no ledger of its own, so the dead run's marks would be graded as the new run's
coverage. Deleting the slice contents, or moving the re-dispatch to a fresh sub-slice, closes that
without any new machinery.

**Bound the wait either way.** `status: truncated` is not a special case. It takes the same ladder,
and the discard-rather-than-resume rule for a partial *slice* is below, which is a different question
from resuming the *agent* for its payload.

**Why exit 1 alone is not enough to pick a rung.** The gate emits the same exit 1 and the same message
whether the agent never launched or finished every phase and could not write, correctly so, since it
grades disk state and nothing else, and reading the payload is not its job. The branch lives here
instead, one level up, where gate step 1 has already put the payload in the parent's hands.

## Truncation

At the turn limit, a subagent that reaches `maxTurns` returns its output marked as partial, and
the parent can resume it. Record:
[`../../../reference/parent-contract-verification.md`](../../../reference/parent-contract-verification.md),
"A turn-limit stop returns partial output, and the parent can resume the agent".

A partial marking says the run stopped; it does not say what reached disk. Because the ledger and
sidecars are written incrementally, a turn-limit stop leaves a half-marked ledger and sidecars for
the sections that settled, and an older harness may return no payload at all.

The run therefore reports through two channels. On disk, the agent writes its index skeleton early
with `Run status: in progress` as the
first non-blank line after the level-1 title heading (the first line starting with a single `#`
and a space, outside a code fence), and replaces it only in its final write. The
gate reads only that slot, so it refuses a stopped run's index and ignores a quoted marker
elsewhere. In the payload, the agent emits its block early and keeps it current, marked
`status: truncated` until the run finishes, and a dispatch that returns no payload is treated as
truncated-without-warning.

**In both cases the parent takes the ladder above in order: resume first where the agent is still
live, then decide about the slice from what the resume returns.** The resume is what tells you
whether the slice is worth keeping. An index still marked in progress is refused by the gate, but
a half-run ledger cannot be distinguished from a complete one by the coverage script alone, and a
resumed agent can say which rows it actually marked, and has
recovered a complete artifact set from retained context. **Discarding the partial slice is what
happens when the resume is refused, unavailable, or comes back without a usable payload**, and
there it is mandatory, with the clear-the-slice rule above, because that is exactly the state the
coverage script cannot grade. The ordering, and the harness guarantees it rests on, are stated once
in
[`../../../reference/parent-contract-verification.md`](../../../reference/parent-contract-verification.md)
("Resume first, then decide about the slice").

## What dispatch does and does not buy

- **Independence**: yes. The verdict comes from a context that did not produce the work.
- **Decorrelation**: no, and it never claimed to. One fresh context is still one prior; N of them
  agreeing is not N independent checks. Decorrelation comes from a reviewer with different priors,
  such as a cross-vendor model, and is orthogonal to dispatch.
- **Bounded summarization loss**: for *content*, yes: the full evidence table, fetch log, and gap
  lists are on disk. For *process*, only as far as those artifacts capture it, which is why the fetch
  log and the gap lists are written outputs rather than working notes.
- **Debuggability**: worse, and worth stating plainly. Background is the default execution mode, so
  a failed run's transcript is not in the conversation at all. The record for that harness
  behavior is
  [`../../../reference/parent-contract-verification.md`](../../../reference/parent-contract-verification.md),
  "Harness facts the dispatch design rests on". The artifact and the payload are the
  evidence; that is why `status`, `coverage`, `preload_token`, and `preload` are mandatory fields
  rather than nice-to-haves. `preload_token` is file-identity; `preload` is provenance.

## Topic caveats for a dispatched run

**A dispatched run does not read the `Research the following topic:` line**, so **do not rely on seeing an unfilled slot**. Whatever the `## Topic` line renders as, a dispatched run takes its topic from the dispatch prompt, and an absent one is a parent-envelope failure the agent reports rather than repairs. A leading `deep` token in that topic is not part of the subject: `topic_as_received` quotes the topic as sent, token included, and the research works on the topic without it. What argument substitution fills is [skills: available string substitutions](https://code.claude.com/docs/en/skills#available-string-substitutions)'s to say; what we found documented about that path: [`../../../reference/parent-contract.md`](../../../reference/parent-contract.md), "Scope and topic do not arrive by argument substitution".

**Caveat, a `${CLAUDE_…}`-shaped token in a topic may not arrive as you typed it**, which is a different question from the paragraph above and not evidence for or against it. What was observed, what is documented, what is not, and the practical rule: [`../../../reference/parent-contract.md`](../../../reference/parent-contract.md) ("A different question"). The `topic_as_received` echo-back in the acceptance gate is what catches it whichever way the substitution actually runs.
