# Changelog for the upstream-drift convention

Notable changes to the upstream-drift contract (SemVer). Changing a required part, the canonical
name, or an enforceability verdict is a major bump; additive guidance is a minor bump; docs-only
clarification is a patch.

## [6.9.0] - 2026-12-23

Changed guidance; minor under this contract's own rule. No required part, canonical name, or
enforceability tier changes.

Claude Code release intake opens no pull request. "Claude Code release intake" now says what the
lane files: one tracking issue per release, with one checklist entry per handoff row and no label,
held as a whole when it contains a replace row.

## [6.8.2] - 2026-12-22

Docs-only clarification, patch. "History is never rewritten" no longer lists ADR sections: ADR
changes go through `/architecture:adr`. No required part, canonical name, or enforceability tier
changes.

## [6.8.1] - 2026-12-08

Docs-only clarification, patch. "A 200 does not mean you got the page you asked for" points at the
2026-08-11 probe's evidence instead of narrating it, and the mirror rung drops its worked
anecdote. No required part, canonical name, or enforceability tier changes.

## [6.8.0] - 2026-11-21

Changed guidance; minor under this contract's own rule. No required part, canonical name, or
enforceability tier changes.

Claude Code release intake files each handoff row as its own lanes App issue, labeled
`source: upstream-apply-changelog`, in place of one issue per release, which intake never split
and admission never took. A row whose key or `Drift key:` line is already on an open lanes App
issue files nothing. A replace row is a nomination for `/harness-ops:audit-native-overlap` held by a
`Hold:` line, a docs-lag row is named in the run summary only, and a plan with a stop reason also
files one stop notice with no row and no label. The "Claude Code release intake" section says so.

## [6.7.0] - 2026-11-20

Changed guidance; minor under this contract's own rule. No required part, canonical name, or
enforceability tier changes.

The hourly triage sweep no longer dispatches intake for a trusted drift issue. The lanes token
broker refuses a github-actions[bot] dispatch for an issue no listed human or lanes App wrote, so
every such run failed after the model ran and then handed the issue to a maintainer. A person now
triages a drift issue; admission still accepts it as its author with its fixed spec. The
"Admission with no owner step" bullet says so.

## [6.6.0] - 2026-11-18

Changed guidance; minor under this contract's own rule. No required part, canonical name, or
enforceability tier changes.

A vendored-copy drift issue enters the issue lane with no owner step, as a hex-pin one does, by
the owner's direction of 2026-11-18: github-actions[bot] wrote it, nobody else last edited it, its
title is `Upstream drift: <id>` and its first body line is the filer's vendored-copy lead. Its
fixed spec runs the skill's update procedure, found from the id's row in
`scripts/upstream-drift-vendored-report.sh`, folds the changes into the skill's distilled files,
adds a changelog fragment and changes only markdown under the plugin's `skills/`, markdown,
`.jsonc` and `LICENSE` files in its `vendor/` baselines, plus that fragment, never a script, hook,
library, manifest, MCP config or eval suite. In a `SKILL.md` outside `vendor/` it changes no
frontmatter line but the sync stamps and no `` !` `` line or fenced block, and it adds, renames and
removes none, and it never edits the update procedure it follows (a skill's `actions/update.md`, or the plugin's `update` skill outside `vendor/`). It is trusted only for an id whose
every vendored row carries the new `files-only` mark (an apply mode that installs no package), so a
row whose update runs `npm install` stays with a person. The workflow runs daily instead of
weekly, so the section is now "Daily drift issues". The "Admission with no owner step" bullet says
so.

## [6.5.1] - 2026-11-18

Docs-only; patch. The release intake workflow checks for a new Claude Code release every hour,
where it checked every ten minutes.

## [6.5.0] - 2026-11-16

Changed guidance; minor under this contract's own rule. No required part, canonical name, or
enforceability tier changes.

The weekly drift issue body holds no text the upstream chooses, since the triage sweep hands it to
intake's triage model: per drifted hex-pin page it gives counts of changed rows, new units and
removed units in place of their paths, and its footer has the agent list them with
`scripts/check-upstream-drift.sh --page <page>`. The lead line and title the trusted drift-issue
rule checks are unchanged. The new "No upstream-chosen text in the body" bullet and the re-audit
paragraph say so.

## [6.4.0] - 2026-11-16

Changed guidance; minor under this contract's own rule. No required part, canonical name, or
enforceability tier changes.

A trusted drift issue enters the issue lane with no owner step, by the owner's decision on #14215
(Q195 (a)): github-actions[bot] wrote it, nobody else last edited it, and its title and first body
line are the two the filer writes for a drifted hex-pin page. The hourly triage sweep dispatches
intake for it, intake writes its verdict, admission and the issue lane accept it as its author,
and its done-when, the issue lane's spec and pr-verify's spec are one fixed template built from
the upstream id, never from its body. It is never split, and the filer's weekly rewrite does not
stop its lane run. A lane run that finds a design-changing take or adapt stops with
`design-change`, which holds the issue for the owner, since the lane cannot file an issue. The
"No hold label" and new "Admission with no owner step" bullets say so.

## [6.3.0] - 2026-11-16

Changed guidance; minor under this contract's own rule. No required part, canonical name, or
enforceability tier changes.

The filer no longer labels a created or reopened drift issue `needs-human`, by the owner's
standing direction that holds against our own actors come off (section 10, re-stated 2026-11-16):
a drift issue is an agent's re-audit, not an owner decision. A reopen no longer adds a label before
it reopens, and removes the `needs-human` an issue filed before this change kept through its close. Drift issues still enter no intake run on their own; the "No hold label" bullet says
what starts the re-audit.

## [6.2.0] - 2026-11-16

Changed guidance; minor under this contract's own rule. No required part, canonical name, or
enforceability tier changes.

Adopting an upstream change is no longer always a person's decision, by the owner's decision of
2026-11-16. For a git-pinned page, an agent re-audits the drifted rows against the upstream head
its issue names, marks each change take, adapt or reject, moves the pin, and opens one pull
request per upstream that merges through the loop lanes; for a vendored row, it restores or
re-vendors the copy. Only a take or adapt that would change one of this repository's skill designs
goes to the owner: the agent files it as its own `needs-human` issue, lists it in the pull request
body, and does not apply it. Lifting the `needs-human` label the filer sets hands the issue to an
agent rather than asking a person to mark each change, and the enforceability row for a fired
trigger names the re-auditing agent as the judge.

## [6.1.0] - 2026-11-15

Additive guidance; minor under this contract's own rule. No required part, canonical name, or
enforceability tier changes.

"Monthly drift issues" is now "Weekly drift issues": one weekly workflow runs every drift check and
the one filer, and the separate weekly workflow over the vendored skills' check scripts, which
failed on drift and opened no issue, is gone. The section names the vendored-skill adapter, its row
table and ids, its exit-code mapping (out-of-contract exits and timeouts are `untracked`), the
`pin=unknown head=unknown` it reports for every row, and the split between a read-only `report`
job and an issues-writing `file` job that receives the reports only when both producers finished.

## [6.0.0] - 2026-11-11

Major: which records carry the as-of date and recheck trigger changes, by the owner's decision D26
(2026-11-11). A stored value is now only a number or string the text records, copied or measured
from upstream: a default, limit, version gate, price, error string, a measured figure (bytes,
milliseconds, a hash, a count, and the version it was measured on beside that figure), or a pinned
SHA.

- A probe record of behavior with no recorded value, a source conflict, and a "no docs page covers
  X" note are pointer records with no stamp; the one-line no-docs-page form drops `as of <date>`.
- A "last researched" or "verified on" date on a record with no such value is dropped.
- Restated upstream behavior stays a defect, not a record to stamp. Recorded decisions keep their
  named trigger and no date, unchanged.
- The enforceability row on stamps beside a pointer, the Adopters note and the git-pin wording
  follow the narrower definition. No verdict changes.

## [5.0.0] - 2026-11-11

Major: a required part changes. A pointer record is now our decision plus a section-anchored
pointer, with no as-of date and no recheck trigger, by the owner's decision of 2026-11-11. The link
checks catch a dead link or moved anchor, whoever fetches the link reads its current content, and
git history records when the line changed. A stored value (a recorded default, limit, version
gate, price, error string, or probe observation kept in a code constant, data file, table of
measured values or observation record) keeps its as-of date and recheck trigger, which the org
standard's "Time-bound external claims need a recheck trigger" requires of a snapshot.

- Title, intro, "A date is never authority" (three record kinds), "Required parts" (two shapes,
  the stored-value one-line layout; probes, source conflicts and topics no docs page covers are stored
  values), "The observability bar", "When a trigger fires" (a pointer never fires), the
  Old-patterns and WebFetch examples, the git-pin wording, and "Why this name" follow the change.
- Enforceability: new rows for the link checks and for a stamp on a pointer; the stamp-trigger row
  now names stored-value stamps. The verdicts on existing rows do not change.
- Adopters: rows naming stamps on pointers keep conforming in decision and pointer; existing stamps
  are not swept in this release.

## [4.3.0] - 2026-11-09

Additive guidance; minor under this contract's own rule. No required part, canonical name, or
enforceability tier changes.

"Monthly drift issues" now covers sources with no git pin and how the filer labels and closes
issues. The filer accepts a report's `pin` and `head` as the literal `unknown`, the form for a
source with no git pin such as a vendored skill, under the id `<plugin>/<skill>`; its issue names the skill and the check to run, and the re-audit
footer is written only when a hex-pin page drifted. A created or reopened issue carries
`needs-human`, added before the reopen, and an in-place edit adds no label; removing the label does
not admit a bot-authored issue. An upstream with an `untracked` page is never closed as clean. The
section also states the accepted cases: muting by closing as not planned or duplicate, and a body
replaced in place on an open issue.

## [4.2.2] - 2026-11-08

Patch: `t3dotgg-tstack.md` joins the adopters. No required part, canonical name, or enforceability
tier changes.

## [4.2.1] - 2026-11-05

Patch: records the owner's decision that the cleaned-state CI gate is deferred until a sweep applies
a disposition, with its recheck trigger, in the enforceability section. No required part,
canonical name, or enforceability tier changes.

## [4.2.0] - 2026-11-05

Minor under this contract's own rule: no required part, canonical name, or enforceability tier
changes. This is the convention engagement of
[#3465](https://github.com/melodic-software/claude-code-plugins/issues/3465), graded against 4.1.0
and read from its [disposition sweep of 2026-11-04](https://github.com/melodic-software/claude-code-plugins/issues/3465#issuecomment-6633945050)
(attribution 0.15.3, copy rubric v5, restated-fact rubric v1). The sweep applied zero dispositions.
That is not evidence the repository is clean.

**The adoption-gate decision of 2026-08-12 is re-derived and upheld; its detector trigger has not
fired.** The trigger asks for a detector shown to separate an upstream restatement from an in-repo
one without a suppression list. The sweep closed 277 files in its ledger with 0 per-instance
suppressions and no carve-out redrawn, but zero suppressions is necessary, not sufficient, and the
277 does not stand as 277 judged files:

- 275 of the 277 closures hold candidates no panel judged; 2 rest on a panel verdict for every
  candidate.
- 5,495 of 5,776 included files got only the automatic scan (stamp check and fingerprint); 281
  were model-read.
- 1,907 of 1,958 merged nominations never reached a panel; 74 candidates did.
- The panel counts (copy 3 upheld and 55 cleared; restated-fact 10 upheld, 9 surviving refutation)
  carry no human adjudication, so they are not precision.

The restated-fact class, whose rubric grades this separation, measures n 9, precision 1.00 and
recall 1.00 on the golden set (`plugins/attribution/CHANGELOG.md` 0.14.12), below
`min_n_per_class` 10, and stays report-only. The detector is model-led with deterministic
verification, so a deterministic, suppression-free gate for the zero-part shape is still not
available. The recorded decision keeps its conclusion; its as-of date moves to 2026-11-05, and its two
sentences about the stamp check now say the check is built and still does not cover this class.

**Enforceability: no tier changes, as of 2026-11-05.** The stamp-trigger row moves from "named but
not built" to "built, off by default, repo override enabled": `/attribution:audit` runs the check
when `trigger_less_stamp_check` is true, the shipped default is false, and
`docs/conventions/attribution.yaml` sets it true here. Its build trigger fired: trigger-less stamps
on `main` measured 87 on 2026-09-06, 49 on 2026-10-28 and 56 on 2026-11-04, all from the
attribution plugin's `check-stamps.sh`. The observability row stays reasoning-only, and "a trigger
has fired" is unchanged because no hash store landed. Fix eligibility is unchanged by this entry:
near-verbatim is fix-eligible by the owner's ruling of 2026-11-02
([#5654](https://github.com/melodic-software/claude-code-plugins/issues/5654#issuecomment-6578852154));
the sweep's one file past every gate was a test fixture its run was fenced from editing.

**The hash-store deferral trigger fired, on its second event.** No doc here defines "fleet
audit"; this entry reads it as an audit over the whole plugin fleet's tracked files, which the
sweep was. Under a narrower definition the outcome is not fired. The sweep's scope held 3,706
parsed stamps across 5,776 files. It read 170 sources (199 of its 200-fetch ceiling attempted),
chosen by citation rank (160) and by copy nominations (39), never by stamp, and checked stamps by
date only, so it completed without re-fetching every stamped claim in its scope. The report-only
runs of 2026-08-28 (9 fetches, 491 parsed stamps) and 2026-10-28 (200 fetches, 3,031 parsed
stamps) met the same event and recorded no evaluation. The first event has no instance on record:
the sweep's 4 expired stamps came from date arithmetic, not from a changed page. As the deferral
prescribes, the hash store is its own designed issue,
[#3567](https://github.com/melodic-software/claude-code-plugins/issues/3567), closed on 2026-09-27
to be reopened when this trigger fires; nothing is built here.

**Not done at this firing.** Dead-pointer wiring: the weekly online link check is a sync-managed
file from `melodic-software/standards` with a read-only token, so routing its dead links to the
attribution demotion path needs a change to that component or a new workflow with a write
permission, an owner decision tracked on
[#9759](https://github.com/melodic-software/claude-code-plugins/issues/9759). The cleaned-state
CI gate: a fix-eligible finding needs a fetched source for its tier and a judge panel for its
class and verdict, so an offline step with no model call cannot decide one, and the stamp rules
it could run fire on text that is no stamp to fix. Four stamp findings on lines added to `main`
from 2026-10-24 to 2026-11-05 were measured (three expired, one trigger-less), and all four were
false: a post's date in a link label, two eval prompts describing a stamp, and a record whose
trigger is labeled "Recheck when". Blocking on them would need the suppression list the
[#2273](https://github.com/melodic-software/claude-code-plugins/issues/2273) decision rules out,
so the gate's predicate is an owner decision on #9759 too. Adopters: no row is added and
[#2297](https://github.com/melodic-software/claude-code-plugins/issues/2297) gets no closure
evidence, because the sweep left 9 relay-eligible restated-fact findings with no pointer or record,
so the repository did not end it conforming.

## [4.1.0] - 2026-11-03

Additive guidance; minor under this contract's own rule. No required part, canonical name, or
enforceability verdict changes.

"Pinned git upstreams" gains "What a row may describe": a row may describe a unit's mechanism and
the problem behind it in our own words, written from what was read at the pin, and never rewords an
upstream sentence. The five-word test, which `/knowledge:absorb-upstream` stated before, now lives
here: a run of five or more words shared with the linked upstream file, or with a **Stated**
cell's source, other than a name, fails the cell. A **Stated** problem cell links to where the
upstream gives the problem. A record of one web page follows the same rules against the page as
read on its as-of date. "Required parts" points at the new section. The absorb-upstream record
template and skill point at it instead of restating it
([#12737](https://github.com/melodic-software/claude-code-plugins/issues/12737)).

## [4.0.0] - 2026-10-26

Major under this contract's own rule: an enforceability verdict changes.

A new section, "Daily Claude Code release issues", covers the `docs/upstream/claude-code.md` record,
whose `changelog through` marker `scripts/check-upstream-drift.sh` skips. A daily workflow runs the
`/harness-ops:changelog` status script and files one issue per release newer than the marker, or
one beyond-the-replay-cap issue when the range is over the cap. A range the status script could
not compute, or a missing marker, fails the run and files nothing. The "A trigger has fired" verdict
becomes detect-then-judge for this record too.

## [3.0.0] - 2026-10-04

Major under this contract's own rule: an enforceability verdict changes.

A new section, "Pinned git upstreams", defines the form for a `docs/upstream/` page that records a
git repository: a pin marker naming `<owner>/<repo>@<40-hex sha>` and an optional `under` scope,
row links carrying that pin, drift inputs (links outside `## Map`, a `## Map` unit only on removal,
a new file under the scope), page status, and one recheck trigger worded the same on every such
page. On these pages the pin stands in for the as-of date, and the content-hashing deferral does
not apply because git blob SHAs are a content hash. `scripts/check-upstream-drift.sh` compares each
pinned page's trees at the pin and at upstream HEAD, with `--report` and `--links` modes, and exits
2 rather than report clean on any unread tree. A monthly workflow keeps one issue per drifted
upstream and fails only on a script error. The "A trigger has fired" verdict becomes
detect-then-judge for these pages and stays reasoning-only for every other record. Pages that
record a docs site keep their own forms. `docs/upstream/` pages adopt the git form as they are
converted, and each joins the Adopters table once it conforms.

## [2.2.0] - 2026-10-07

Additive guidance; minor under this contract's own rule. Rung 1 now covers any publisher through
the docs lookup (`/discovery:read-docs` over `lib/fetch-docs.sh` and `lib/docs-cache.sh`): raw
`.md`, `Accept: text/markdown`, a `.md` suffix, the origin's `llms.txt` link, or converted HTML.
WebFetch is rung 2, for finding a page and small questions, with a pointer record to the tools
reference WebFetch section and a dated truncation measurement (2026-10-04). The hashing section
states that cached section hashes now expire notes, and that a stamp hash store stays deferred
([#6020](https://github.com/melodic-software/claude-code-plugins/issues/6020)).

## [2.1.0] - 2026-10-02

Additive guidance; minor under this contract's own rule. No required part, canonical name, or
enforceability verdict changes.

"Required parts" names the context-glue Pointer form, `when <situation>, fetch <link to the exact
upstream section> live`, and uses it in the template. New records use it; a Pointer in the 2.0.0
form, `for <topic>, see <link>`, still conforms. The record parts may sit on one line under the
decision prose; in that layout a post's correlate note, where no docs page covers the topic, may
take the Pointer line's place, ending `no docs page covers <topic> as of <date>`.

## [2.0.0] - 2026-10-01

Major under this contract's own rule: the required parts change.

A conforming record now stores no upstream text, quoted or paraphrased. Its parts are our decision
in our own words, a pointer to the exact upstream section, an as-of date and a recheck trigger. The
restated claim and its basis are gone. A probed behavior points at the probe and may state what it
observed; a source conflict is recorded only as "pages X and Y disagree on topic T"; and one named
exception, "Old-patterns mapping tables", admits an old-to-current name table inside a skill's
"Old patterns" section where the skill-authoring guidance recommends one. The fetch
route's "No verbatim quote, no claim" rule becomes "No read, no verdict": the matched span stays in
the run's working data, never in the record. The worked instances no longer quote upstream pages.
The Adopters rows are restated for the new shape, and records still in the 1.x shape are tracked in
[#5684](https://github.com/melodic-software/claude-code-plugins/issues/5684).

## [1.7.0] - 2026-09-30

Additive guidance; minor under this contract's own rule. No required part, canonical name, or
enforceability verdict changes.

The fetch-route section now names `lib/fetch-docs.sh` as the rung-1 implementation, carried by each
plugin as `scripts/fetch-docs.sh` and kept identical by `scripts/sync-fetch-docs.sh`. It states the
index-listed identity rule (a slug the publisher's index does not list is unread, never fetched),
the publisher profile (`--profile`, default `anthropic`) that names the index, path prefix, raw
channel and content types, and that the script never falls back to another channel: a page whose
channel does not resolve is recorded unread with a reason, and the reader drops a rung and says so.

## [1.6.3] - 2026-09-01

Recorded near-miss evidence ADJACENT to the content-hashing deferral; docs-only, the deferral's
verdict does not change and its trigger has NOT fired.

The context-engineering-integration corpus pass (signed off 2026-09-01; its decision contract is
contract tier and was pruned before merge, surviving as the `<details>` paste in its pull request,
with the durable evidence in
[`docs/specs/context-engineering-corpus-knowledge.md`](https://github.com/melodic-software/claude-code-plugins/blob/9a0d6f5cf47098fa73bb4b8bb41336be1945c70e/docs/specs/context-engineering-corpus-knowledge.md))
found the live
anthropic.com/research/building-effective-agents page silently revised after publication: the
page still says "Published Dec 19, 2024" while its body now names models and products that
post-date that date, so any citation of "the December 2024 post" at that URL quotes post-hoc
edits. This is the failure class a stored content hash would flag, but the deferral's recheck
trigger ("a stale stamp causes a real defect a stored hash would have flagged, or a fleet audit
completes without re-fetching every stamped claim") has not fired: no committed stamp on that
page exists, so no stale stamp caused a defect in a tracked record. Recorded here as adjacent
evidence for the eventual designed issue the deferral itself prescribes ("a hash store becomes
its own designed issue, not an inline addition here"); that issue is filed as a tracker item by
the integration effort. The deferral stays as written.

## [1.6.2] - 2026-08-31

Recorded firing of the no-adoption-gate decision's recheck trigger; docs-only under this contract's
own rule (the enforceability verdict does not change).

The 2026-08-12 recorded decision ("no CI gate is built for adoption of this convention") names as
its trigger "a third unstamped upstream-fact carrier reaches `main`". The skill-frontmatter
alignment sweep's verified census found eleven prose surfaces restating frontmatter facts with no
stamp and no trigger, plus three constant-encoding scripts with undated stamps, all on `main`. The
trigger has fired, several times over. Re-derived outcome: the decision is **upheld**. Its premise
is unchanged: classifying a sentence as an upstream restatement is reasoning-only under the tiers
doc, and a harness-vocabulary grep still fires on every correct citation, so a gate would train
authors to suppress it. The remedy that actually ran is editorial: the same sweep converted all
eleven surfaces to pointers or four-part records and dated the scripts' stamps. The candidate
detector shape the decision's second reopen condition asks for ("a detector that separates an
upstream restatement from an in-repo one without a suppression list") is now tracked as a proposed
redesign of the `provenance` plugin rather than as a CI gate: an LLM nomination lens for restated
upstream facts, with this sweep's census as its golden corpus. That proposal's fate is that issue's,
and this decision stays as written until its trigger fires again.

## [1.6.1] - 2026-08-28

Docs-only clarification; patch under this contract's own rule. No required part, canonical name, or
enforceability verdict changes.

The passage recording that the raw-`.md` fetch route was hoisted from two independently derived
surfaces named one of them by a path into a skill-private file and the other by slash invocation, in
a single sentence. Both now use the slash form, which is what ADR 0018 requires of `docs/**` and
what the sibling clause already demonstrated.

## [1.6.0] - 2026-08-21

New adopter row: `docs-hygiene:write-for-humans`' source records, four four-part records over the
external writing standards that skill falls back to (Diátaxis, Google developer documentation style,
ASD-STE100, Global English). Three carry a publication-event trigger because those are versioned
publications: an STE issue, a Global English edition, a Diátaxis revision. The Google record
carries a page-content divergence instead, since that guide is a continuously-edited site with no
edition to pin; the contract admits either shape, and the row says which record uses which rather
than flattening all four to one description. Tabled only after confirming all four conform, per the
rule that a known-unstamped carrier belongs in an issue rather than a row. Additive; minor under
this contract's own rule.

## [1.5.0] - 2026-08-17

New adopter row: the `ai-slop` tell catalog's revision-pinned record over Wikipedia's
"Signs of AI writing" page, with a recurring recheck trigger (each `ai-slop` release and each
fleet audit) and a recorded fetch-gap note the trigger covers. Additive; minor under this
contract's own rule.

## [1.4.0] - 2026-08-12

Closes the **adoption** gap rather than a design one: the contract already owned verification
stamps, recheck triggers, and the rule that the name binds on touch, but plugins restating upstream
harness facts in bare prose had no route into the Adopters table and nothing made a stale claim
surface ([#2273](https://github.com/melodic-software/claude-code-plugins/issues/2273)). Additive
guidance; no required part, canonical name, or enforceability verdict changed.

- **The Adopters table now says how a post-1.0.0 row gets there, and what disqualifies one.** The
  preamble read "Migrated at this contract's 1.0.0", which any appended row would have quietly
  falsified. It now separates the migrated rows from later on-touch adoptions and requires each
  later row to name the release that added it. It also states the bar the third column already
  implied but never wrote down: **a surface is tabled only once it conforms**, so a carrier known to
  be unstamped is a tracked issue rather than a row. That column is a promise to a reader, and
  tabling an unstamped surface would assert exactly what the reader would then not get.
- **The fleet's open carriers are recorded where that rule sends them.** A sweep of `plugins/**` for
  surfaces stating an upstream harness behavior with no source, date, or trigger found 12 carriers
  across 11 plugins, filed with quoted lines at
  [#2297](https://github.com/melodic-software/claude-code-plugins/issues/2297), along with the
  files checked and found *conforming*, and the sweep's own limitation (a file-level citation gate
  under-represents mixed files, so the list is a lower bound and says so). None is tabled here.
- **An adoption CI gate is deferred, recorded as a decision with its own trigger.** The
  decisive finding is that the check §Enforceability already names, which flags a `Verified <date>`
  carrying no trigger, **would not have caught the case that prompted the question**
  ([#2207](https://github.com/melodic-software/claude-code-plugins/issues/2207)): that surface
  carried no stamp at all, so a stamp-anchored grep had nothing to match. The named check is shaped
  for a half-conforming record; the failure that ships is the zero-part one, and separating an
  upstream restatement from an in-repo fact is a judgment about meaning, reasoning-only under the
  tiers doc. A harness-vocabulary grep fires on every correct citation too, and a gate that forces
  routine suppression trains authors to bypass it. Recorded with a basis and an event trigger,
  either a third unstamped carrier reaching `main` or a demonstrated detector needing no suppression
  list, so the deferral expires on evidence rather than on a date. The existing named-not-built check and
  its own build trigger are unchanged.

## [1.3.0] - 2026-08-11

Closes two holes in [§Reading the basis: the fetch route](README.md#reading-the-basis-the-fetch-route)
that 1.2.0 left open, both found by the fleet using it. Additive guidance; no required part,
canonical name, or enforceability verdict changed.

- **A `200` does not mean you got the page you asked for, and 1.2.0's rung 1 implied it did.** The
  rung guarded against truncation and against a channel that 404s, but not against a channel that
  succeeds with the wrong page. A retired slug is silently aliased to its successor with no
  redirect, no `Location`, and no notice in the body: `slash-commands.md` returns `200` with
  82,668 bytes titled
  "Extend Claude with skills", **byte-identical to `skills.md`** (both SHA-256 `a833dd5c…`), with
  `0` redirects reported (verified 2026-08-11). An invented slug still `404`s, so the aliasing is
  specific to slugs that once existed. This failure outranks truncation: a term the *requested*
  page owns comes back missing from a full, healthy-looking body, so the false absence carries
  every outward sign of a good read. Identity is now part of rung 1, with two cheap checks:
  confirm the slug against `llms.txt` (across ten slugs, the nine live ones appear as
  `docs/en/<slug>.md` and only the aliased one does not), and read the body's first heading before
  quoting it. A missing slug is a prompt to find the successor in the index and cite **that** slug.
- **An absence claim now carries its scope, because the rung ladder only ever bounded one scope
  down.** 1.2.0 said a truncated read supports no absence claim; it never said a *complete* read of
  one page supports no claim about the product. Two moves break it: widening the subject (searching
  `hooks`, concluding "Claude Code has no X"), and searching a phrase rather than the capability.
  It joins the binding list at the top of the section, which now states **three** rules rather than
  two. The count is part of the normative text, so a reader can tell a binding rule from an
  explanatory aside.
  Worked instance, verified on `hooks.md`: "verbose hooks" appears **zero** times while the same
  page documents enabling verbose mode with `Ctrl+O` or `--verbose` for async hook notifications,
  and `CLAUDE_CODE_DEBUG_LOG_LEVEL=verbose` for matcher counts, so a phrase search licenses a
  false nonexistence claim from a complete read of the right page. An absence claim states the
  corpus and the terms tried.
- **Stated as its own rule because it is the reason to care: a sound conclusion on a false premise
  is fragile, not safe.** The instance above kept its conclusion on a corrected premise
  ([#2190](https://github.com/melodic-software/claude-code-plugins/pull/2190)); the next reader who
  checks a false premise discards the conclusion with it.

Both holes were found by the 2026-08-11 stamp re-verification
([#2187](https://github.com/melodic-software/claude-code-plugins/pull/2187)) applying 1.2.0 at
scale, the convention's own recheck discipline surfacing gaps in the convention, one release after
it shipped.

## [1.2.0] - 2026-08-10

Adds [§Reading the basis: the fetch route](README.md#reading-the-basis-the-fetch-route): a rung
ladder for reading an upstream page the firing procedure already tells you to re-fetch. No required
part, canonical name, or enforceability verdict changed. The four parts and the observability bar
are untouched; this says how the basis is read, which every firing already depended on and no
surface owned.

- **The failure the rung ladder closes is a false negative, not a fetch error.** A summarizing fetch
  of a long page truncates, and a summarizer then answers "what does this page contain" from the
  truncated span, an answer indistinguishable from genuine absence. `env-vars` produced exactly
  that on three independent fetches. Two rules bind every read regardless of rung: no verbatim
  quote, no claim; and a truncated read supports no absence claim, ever.
- **Rung 1 is the default: `curl` the `.md` channel and search the file locally**, verified
  against `env-vars` on 2026-08-10 (361,797 bytes, 458 lines, 315 variable rows including the
  `CLAUDE_CODE_MAX_*` range that had truncated away three times; two fetches, identical SHA-256).
  Rung 2 is a summarizing fetch, admissible only when the read shows the page arrived whole. Rung 3
  is a verbatim mirror.
- **The route is hoisted, not invented: two surfaces derived it independently.**
  `claude-ops`'s `changelog` skill carried it page-scoped; `knowledge`'s `docpage-digest` publisher
  profile carried it claim-scoped, binding absence-establishing fetches to `curl` on the raw `.md`
  channel after two of its own runs asserted a false absence. Two independent derivations is the
  signal a rule wants an owner, and the one-owner-per-concern rule puts the general form here while
  leaving their scope-specific detail with them. The profile's warning that a raw-markdown channel
  can 404 per page is carried across as the reason a run verifies the channel before trusting the
  rung.
- **The mirror rung keeps the freshness-corroboration protocol from
  [#2182](https://github.com/melodic-software/claude-code-plugins/pull/2182)** and generalizes its
  bar: corroborate against a fact the page's own content can only carry after a known upstream
  change, never against the mirror's self-reported sync time. A mirror-based record says on its face
  it is one rung below primary and states retirement of that basis in its trigger.
- **Currency of a rung-1 read is fixed at what the docs actually support**: the fetch date and
  nothing more, because the endpoints publish no per-page content date. The 2026-08-10 fetch
  independently re-confirmed that 1.0.0 header finding: `Last-Modified` came back equal to `Date`.

## [1.1.0] - 2026-08-10

Adopters registry gains a row for
[`plugin-philosophy` recorded gate runs](../../plugin-philosophy.md#recorded-gate-runs)
([#2175](https://github.com/melodic-software/claude-code-plugins/issues/2175)). No required part,
canonical name, or enforceability verdict changed.

- The new table is the registry's first entry of the **recorded-decision** kind that also carries a
  per-row trigger: each row states the observable event for its own verdict, rather than the
  divergence-at-fetch trigger the component-stances and `official-docs` rows share. The row says so,
  so a reader does not carry the wrong firing rule across from the sibling table.

## [1.0.0] - 2026-07-26

Initial published contract
([#1638](https://github.com/melodic-software/claude-code-plugins/issues/1638)): one name (recheck
trigger) and one shape (dated verification stamp + observable recheck trigger) for records derived
from upstream-owned sources.

- Canonical name adopted from `melodic-software/standards`
  `conventions/engineering/documentation-and-citations.md`; "revisit trigger", "re-trigger",
  "re-derivation trigger", and "what would reopen it" become superseded synonyms that migrate on
  touch.
- Required parts fixed: claim/decision, basis, as-of date, recheck trigger; observability bar
  stated; date-is-never-authority rule stated.
- Firing procedure stated per record kind: four-part records re-fetch their cited basis and refresh
  their date; named triggers on in-repo decisions re-derive from the state the trigger names.
  Read-time validation is distinguished from a firing: a lookup that finds no drift obliges no
  edit; divergence at fetch is what fires.
- Drift-signal finding recorded: no `ETag` and no per-page `Last-Modified` on the official docs'
  raw-markdown endpoints (verified 2026-07-26 by header inspection), so content hashing is the only
  viable mechanical drift signal; the fleet defers building a hash store, with its own recheck
  trigger.
- Enforceability classified per `enforceability-tiers.md`; the stamp-carries-trigger presence check
  named as the one deterministic candidate, deferred per the routing rule.
- Migrated citing surfaces: hook-config-delivery, ecosystem-commands, loop-lane, topic-docs,
  plugin-philosophy (component stances + registry row), official-docs, migration-playbook. The
  adopter table states per row what the surface carries: conforming four-part records, named
  triggers on an in-repo decision, or deliberately trigger-less terminal exclusions.
