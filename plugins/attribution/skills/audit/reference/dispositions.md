<!-- GENERATED from docs/contracts/link-dispositions/README.md by scripts/sync-shared-copies.sh. Do not edit this copy:
edit the canonical source, then rerun the script. -->

# Dispositions: what `fix` is allowed to do, and what guards each edit

Read this whole file inside `fix` or `sweep`. The default `audit` action never edits, so it reads
only "Fix eligibility" below, to report which findings `fix` could reach. `fix`, `sweep` and
`audit` are actions of `/attribution:audit`.

This file is copied into plugins by the marketplace repository's `scripts/sync-shared-copies.sh`,
its text unchanged under a generated header, so it contains no relative markdown links;
`scripts/shared-copies.txt` there lists the copies. Every other path in backticks is relative to
the `/attribution:audit` skill folder (`plugins/attribution/skills/audit/`), except
`skills/audit/evals/...` and `CHANGELOG.md`, which are relative to the plugin root
(`plugins/attribution/`).

## Fix eligibility

This section is the one statement of which findings `fix` and `sweep` may edit. A finding is
fix-eligible only when all three hold:

- **Class gate: the class is `near-verbatim`.** It is the one class declared fix-eligible, on a
  golden-set measurement against copy rubric v5 (see "Adjudications become fixtures" below).
  `verbatim`, `paraphrase`, `summary` and `restated-fact` stay report-only.
- **Tier gate: the tier is `fingerprint-confirmed`**: a matched span above the separation rule
  against an identity-checked live source. A `near-verbatim` finding at any other tier stays
  report-only.
- **Verdict gate: the judge panel was unanimous and no review veto fired.** A split or a veto
  routes the finding to the human whatever its tier.

Everything else reaches the human report and stops there: a `verbatim` copy even when
`fingerprint-confirmed`, a judged-similar passage, a suspected paraphrase, a `not-found` outcome,
a split judge panel, a vetoed finding. A finding that is not fix-eligible is not "a fix awaiting
approval"; it is a report. An eligible finding still passes every edit-time guard below: the
matched-span fence, pointer liveness, and the semantic-diff revert.

## The five dispositions

Three edit. Two do not.

| Disposition | What it does | When it is right |
|---|---|---|
| `convert-to-pointer` | Replaces the restatement with a link to the source | The reader can follow the link at the moment they need the fact |
| `trim-to-citation` | Keeps a short quoted excerpt, attributed, and drops the rest | A specific span is worth quoting verbatim and the surrounding restatement is not |
| `condense-to-stamped-record` | Condenses to a record: the surface's own decision in its own words and a pointer, plus an as-of date and a recheck trigger when the decision stores a number or string copied or measured from upstream | The surface must act on the fact even when the source is unreachable |
| `leave-with-reason` | Records why the passage stays | A carve-out applies, or a review veto fired, or the human decided |
| `neutral-not-found` | Records that no source was identified | Budgets were exhausted; every searched surface is named |

## Choosing between the three edits

The question is not "how similar is this to the source". The fingerprint already answered that.
The question is **what a reader loses if the local text goes away**.

Ask them in this order:

1. **Does the surface have to work when the source is unreachable?** If yes, it condenses to a
   stamped record. It never takes a bare `convert-to-pointer`, whatever the containment score.
   This is the offline-load-bearing constraint and it is absolute. A pointer in a surface that
   must function offline is a regression dressed as a fix. Surfaces that qualify: anything a
   subagent reads mid-dispatch, anything that runs in a sandbox without network, anything whose
   whole purpose is to answer without a fetch.
2. **Is a specific span worth quoting verbatim?** An exact error string, a precise limit, a term
   of art whose wording is the fact. Then `trim-to-citation`: keep that span quoted and
   attributed, drop the restatement around it.
3. **Otherwise, `convert-to-pointer`.** Cite the source and let the reader fetch it. This is the
   preferred end state and the one that removes the drift risk rather than dating it.

**Read frequency and fetch cost weigh here, and only here.** A passage read on every run of a
hot path is a stronger candidate for condensing than for pointing, because the fetch cost is
paid repeatedly. That is a disposition argument. It is never an allowance argument: "this is
read often" does not make a copy acceptable, it makes a stamped record the right repair.

## The stamped record, when condensing

A condensed record stores no source text, quoted or paraphrased. It carries these parts or it is
not one:

1. **The decision**: what the surface does, in its own words, narrow enough to check. Where the
   surface must act on a value offline, the value appears as the surface's own setting or firing
   rule, never as a sentence describing what the source says.
2. **The pointer**: the specific URL, with the anchor of the exact section where one exists. A
   record with no pointer is not re-checkable.
3. **The as-of date**: when the decision was last derived from the source.
4. **The recheck trigger**: the observable event that obliges re-deriving it.

Parts 3 and 4 belong to a stored value: a decision that holds a number or string copied or measured
from upstream (a default, limit, version gate, price, error string, measured figure or pinned SHA),
which is what an offline surface acting on the fact usually holds. A condensed record whose
decision holds no such number or string, an observed behavior included, is a pointer record:
the decision and the pointer alone, with no as-of date or trigger, since a link check catches a
dead pointer and whoever fetches it sees what changed.

The labels the marketplace's upstream-drift convention uses are `**Pointer**`, `**As of**` and
`**Recheck trigger**`, each on its own bullet under the decision.

A date alone is not a trigger. "Recheck periodically" is not a trigger. A trigger names an event
someone could notice: a major version bump, a named page changing, a deprecation landing. If you
cannot name one, that is a signal the passage wanted `convert-to-pointer` instead. A claim
nobody can say when to re-check is a claim nobody will re-check.

Write the record so `check-stamps.sh` can parse it: an ISO 8601 date (`YYYY-MM-DD`) within a
short span of a stamp keyword. A month-name or bare-year date is honest prose but the checker
declines it, and a stamp the checker cannot read is a stamp that never expires.

## Restated facts: report-only

A `restated-fact` finding (a passage that states a value, default, limit or field list an
external source owns, judged by the restated-fact rubric) is never `fingerprint-confirmed`, so it
is never fix-eligible. `fix` and `sweep` do not reach it: no guard below runs on it and no edit is
applied. It is reported and routed behind the human gate, and the human applies the disposition.
The dispositions below are what the report recommends, not what a run performs.

| Disposition | Recommend it when |
|---|---|
| `convert-to-pointer` | The reader can follow a link at the moment they need the fact, and the surface does not have to work offline. |
| `condense-to-stamped-record` | The surface must act on the fact without the source. The offline-load-bearing rule above still applies: it selects the stamped record over a bare pointer whatever the finding's tier. |
| `leave-with-reason` | A carve-out applies (a conforming pointer or record, owned content, a distilling-file surface whose own attribution enumerates the fact, quoted and cited text), or the human decided. |

A recommended record carries the parts above: the surface's decision in its own words and the
pointer, and, for a stored value, an ISO 8601 as-of date `check-stamps.sh` can parse and a trigger
naming an event someone could notice. When a stored value has no such trigger, recommend
`convert-to-pointer`.

## Guards, all of which must pass before an edit is kept

Per file, in this order. Any guard that fails reverts that file's edits and routes the finding
to the human with the guard's own reason.

1. **Pointer liveness, at edit time.** Every URL the edit introduces or leaves behind is fetched
   and identity-checked (see `reference/source-fetch.md`). A pointer to a dead or aliased target
   is worse than the copy it replaced: the copy was at least readable. A target that fails the
   check does not get pointed at.
2. **The semantic-diff guard, fresh-context and blind.** A separate agent reads the before and
   after **without the rewrite rationale** and reports what a reader can no longer learn from
   the after. Withholding the rationale is the whole mechanism: an agent told why the edit was
   made will reliably find that the edit achieved it. It flags semantic loss, new ambiguity, and
   quote damage. Any flag routes to the human rather than being argued down.
3. **The edit stays inside the finding's span.** `fingerprint-confirmed` findings carry the
   module's exact matched span, which is what makes this checkable. An edit reaching outside it
   is out of scope for this finding, however good the idea.
4. **Carve-outs re-checked at edit time.** A passage inside a quotation context, a conforming
   stamped record, or a vendored tree is not edited, even if a finding reached this point.

**`fix` and `sweep` apply dispositions to hand-written markdown only.** A corpus file can be the
rendered output of a generator whose source of record lives outside the markdown corpus, in a
data file, and whose rendering carries a never-hand-edit marker in its own header. A fix applied
to such a rendering edits a file its own header forbids editing, and the next regeneration
overwrites it. Check the file head for a generated-output marker before applying any
disposition. A file that carries one is not edited: its findings are reported and routed to the
human, and each names the generator's input as the fix site. The exclusion is the marker, never
a list of files. No script enforces this check.

## The demotion path when a pointer later dies

A pointer that was live at edit time can die later. That is a foreseen state with a defined
repair, not a defect in the disposition.

- A dead target demotes to a **stamped record**, if the fact is still knowable and still needed:
  the surface's decision, the now-dead pointer marked as such, the original as-of date, and a
  trigger naming the recovery of a live source.
- Where an archived snapshot of the original page exists, demote instead to an
  **archived-snapshot citation**, pointing at the archive and saying it is an archive.
- Never silently re-expand the pointer back into a copy. The copy is what the fix removed, and
  restoring it discards the record of why.

Wiring a repository's link-check lane to notice dead pointers is consuming-repo integration, not
plugin machinery. This file owns the repair; the consuming repo owns the trigger.

## Adjudications become fixtures

Every disposition is an adjudication, and two of them are measurements the golden set does not
yet contain. A finding the human rejected is a false positive nobody has scored. A copy someone
found later, by hand, that this audit walked past is a false negative nobody has scored. Both are
worth more than the report they appeared in, and both are lost unless the loop below runs.

**Rejected findings and discovered misses are converted into golden cases.** The set lives at
`skills/audit/evals/fixtures/golden/`, one directory per case, carrying `case.md`, `expected.json`
and, where the case needs one, `source.md`. Each directory is named for what its case tests, which
means the name states the case's answer; a case is relabeled, and its harness scaffolding
dropped, before any subagent reads it, per `reference/nomination.md` "Neutral labels
(required)". A class stays report-only until the set carries it past `min_n_per_class` at or
above the precision bar and the owner declares it in "Fix eligibility" above. `near-verbatim` is
declared on its copy rubric v5 measurement; a rubric version bump lapses that declaration until
the set is re-scored, per `reference/rubric.md`.

Convert like this, in order:

1. **Rewrite the material synthetically. Never paste the real text.** This is not a preference and
   it is not about the sweep's convenience. A fixture holding real externally-owned prose would
   make this repository carry the exact defect this plugin exists to find, in the one tree that
   is categorically excluded from its own scan and so could never report it. Invent a fictional
   product and rewrite the passage against it, preserving nothing but the shape that produced
   the wrong verdict: the rotation density, the citation distance, the register, and the ratio
   of copied text to host file. If the shape cannot survive the rewrite, the case is not
   ready; say so rather than shipping the original.
2. **Write the verdict you adjudicated, not the verdict the run produced.** A rejected finding
   becomes a case with `negatives: true` and a note naming the carve-out or the failing criterion
   that cleared it. A discovered miss becomes a positive with the class, the tier its evidence
   actually supports, and the span. The point of the case is the disagreement.
3. **Keep it readable before you call it landed.** `check-orphaned-fixtures.sh --check` fails on a
   fixture file no grader names, and a golden case nothing reads is a case that measures nothing.
   The skill's own tests name `case.md`, `source.md` and `expected.json`, and
   `scripts/fingerprint.test.mjs` reads every case directory's `case.md`, so a case directory with
   only those three files passes the gate; any other file name needs a test that reads it. Behavior
   cases go in the plugin suite (`plugins/attribution/evals/<case>/case.yaml`), checked with
   `/evals:validate`.
4. **Re-score the whole set, not the new case.** Precision and recall are properties of the set.
   Record the new per-class n, precision and recall in `CHANGELOG.md` beside the previous ones, so
   a class crossing its gate is a visible event with a date rather than a discovery.

Two limits on the loop, both of which matter more as the set grows:

- **A rubric change invalidates the measurement, not the fixtures.** `rubric.md` is versioned with
  the plugin. A criterion or carve-out that changes means every recorded figure was measured
  against a rubric that no longer exists, and the set has to be re-scored before any gate decision
  cites it. The cases survive; the numbers do not.
- **Cases the sweep produced are not a random sample.** They are the cases this detector already
  got wrong, which is what makes them worth having and also what makes them a biased estimator of
  precision on the corpus at large. Report the two populations separately once the adjudicated
  cases outnumber the authored ones, rather than letting a set of known-hard cases stand as a
  measurement of ordinary performance.

## Sweep closure

Under `sweep`, one tracked file at a time: apply the verdicts, run every guard, close the file,
move on. **A file is closed when every finding in it carries a disposition or an explicit
neutral outcome**, never when the interesting ones are done. Record each closure in the sweep
ledger with its dispositions and guard outcomes, so an interrupted sweep resumes without
re-deciding files it already closed, and so the closure count is a fact rather than a memory.

The ledger is `.work/<topic-slug>/sweep-ledger.md`, and `scripts/sweep-ledger.sh` writes and
reads it. `close` refuses an entry missing any of the first three fields below and a file already
closed. The script checks an entry's shape and the arithmetic of the spend, never whether a
disposition is right: it cannot know how many findings a file had, so "one per finding" and the
truth of each guard outcome stay the run's own claim. Each closure carries five things, and an
entry missing any of them cannot support a resume:

1. **The file** that closed, by repo-relative path (`close <file>`).
2. **The dispositions** applied in it, one per finding, `leave-with-reason` and
   `neutral-not-found` included (`--dispositions`).
3. **The guard outcomes** for that file, one flag each: pointer liveness (`--pointer-liveness`),
   the semantic-diff verdict (`--semantic-diff`), the in-span check (`--in-span`), and the
   carve-out re-check (`--carve-out`). Any non-empty text passes, `n/a` included, because a
   file that only leaves findings has no pointer to check.
4. **The fetches spent** against `corpus_fetch_ceiling`, as a running total for the sweep rather
   than for the file. The run adds each batch with `spend <n>`, and `close` stamps the running
   total on the entry.
5. **The cache entries** the sweep holds: each source URL with its sha256 and the time it was
   fetched (`cache-add`), so a resume can re-validate an entry (`cache-check`) instead of reusing
   it unseen.

Fields 4 and 5 are what make the ceiling and the cache per-sweep rather than per-invocation. The
ledger opens with the sweep's id and the checkout it started in (`init` writes both), and every
call refuses a ledger that names another checkout. The ledger is checkout-local and never tracked; `SKILL.md` "Sweep" carries what a resume does with
these fields, and why a sweep resumed in a different checkout is a new sweep rather than a
continuation of this one.
