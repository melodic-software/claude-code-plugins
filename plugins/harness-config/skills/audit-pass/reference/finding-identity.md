# audit-pass: finding identity

This file owns §1: what identifies a finding, meaning the `(check, claim, sites)` tuple, `surface`, `anchor`,
normalization, and the derived `finding_id`.

Terms: [terms.md](terms.md). Full index: [run-contract.md](run-contract.md).

**Recheck trigger:** re-verify the SARIF citations below (§3.27.12, §3.27.17, §3.29.4) if OASIS
publishes a SARIF spec revision beyond v2.1.0 that renumbers or changes those sections, or if
GitHub's CodeQL `fingerprints.ts` changes how it computes a result's partial fingerprint or which
location(s) it hashes, the divergence the "Two deliberate divergences" section below documents
against.

## 1. Finding identity

Prose judgments are undiffable. Identity is three parts, emitted machine-readably, and the third is
a **set**, because a cross-surface finding is about a relation between sites, not about one site
with a footnote.

```text
identity = (check, claim, sites)
sites    = sorted([(surface, anchor), …])   # one entry, or two for a pairwise finding
```

- **`check`**: fully qualified, `<plugin>/<skill>/<check>`. A bare check id is ambiguous across
  catalogs.
- **`claim`**: the check's canonical claim id plus its bound parameters, never free prose. Prose is
  a rendering of the claim, never the claim itself. **The template set comes from the delegated
  invocation's own output, never from the owning plugin's files.** This pass dispatches skills and
  never reads inside one, so a template set it could learn only by opening another plugin's catalog
  is one it can never learn, and requiring one would make every finding unemittable. An invocation
  that declares its templates is validated against what it declared. An invocation that declares
  none is **claim-unqualified**: the pass binds
  `claim` to the check's own id with no parameters, and names that catalog in the report's coverage
  notes as owing a declaration. The fallback is coarse deliberately. It merges the distinct claims
  one check can make at one site onto a single identity, which is a precision loss the coverage note
  states rather than hides. And it is stable across runs, which is the one thing identity cannot do
  without.
- **`sites`**: the set of `(surface, anchor)` pairs the finding is *about*, canonically sorted by
  the byte ordering of `surface \x1f anchor`. **Sorted, because an ordered pair hashes X-versus-Y
  differently from Y-versus-X.** The same conflict would then be reported twice and would not
  survive a re-run that happened to visit the surfaces in the other order.

**A cross-surface conflict is one finding with two sites, never two linked findings.** SARIF reserves
separate results for "distinct occurrences … which could be corrected independently"
([§3.27.12](https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html), verified 2026-07-24; recheck when a SARIF release rewrites that section).
A contradiction between two instruction surfaces is retired by fixing *either* side, so the two sides
are not independently correctable and are not two results.

### One site per finding, and the one exemption

**A finding carries exactly one site, unless its claim is pairwise.** A check that found the same
defect at several sites emits **one finding per site**, split mechanically, each carrying the same
non-identity `group` value. The only exemption is a claim whose truth is a *relation between two
sites* and which is retired by fixing **either** side, of which the cross-surface conflict check is
the one this pass dispatches. Those stay two-sited and are never split, because splitting them would
assert two independently correctable defects where there is one contradiction.

The rule has the same source as the two-site exemption, read the other way. SARIF reserves separate
results for "distinct occurrences … which could be corrected independently"
([§3.27.12](https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html), verified 2026-07-24; recheck when a SARIF release rewrites that section),
and twenty-one sites of one over-prescriptive instruction are twenty-one independently correctable
occurrences. GitHub's consumer settles the practical half: it keys on `locations[0]` and ignores
every location past it, so a multi-site finding is already carried as its first site by the
ecosystem's most common reader.

**What the split protects is the suppression record, and that is why it is a correctness bug rather
than a presentation preference.** `finding_id` hashes every site, so an unsplit twenty-one-site
finding has one id derived from all twenty-one. Fixing one site changes the tuple, changes the id,
strands the operator's suppression as stale, and lets P2 read the old id's disappearance as
convergence while twenty sites remain unfixed. Split, each site is its own id: fixing one retires
exactly one finding, and the other twenty keep both their ids and their suppressions.

**`group` is outside the hash, and is stable under fixing any one site.**

```text
group/v1 = "g:" + sha256(check 0x1F claim) truncated to 16 hex
```

It is derived from `check` and `claim` alone, never from the sites, which is the property that makes
it useful: it is the same value before and after any site is fixed, added, or removed, so a report
can keep presenting one claim's occurrences together across runs without the grouping renaming
itself on every partial fix. Hashing the site set instead would put the churn the split removes back
into the field meant to survive it. `group` is a presentation and remediation field on the same
footing as `primary_site`: changing it, or dropping it, leaves `finding_id` untouched.

**Residual, stated rather than hidden.** Under the claim-unqualified fallback a check's distinct
claims collapse onto its own id, so split findings from one check land under one coarse `group` even
where the underlying claims differ. That is the same precision loss the fallback already declares,
arriving in a second field; the report's coverage notes name it there too, and it closes when the
delegate declares its claim templates.

**`primary_site` and `related_site` are presentation and remediation fields, outside the hash.**
Which side a report leads with, and which side a `--fix` proposes editing, is a routing judgment:
project scope is editable, user scope is routed, managed policy never. Routing must be free to
change without renaming the finding.

### `surface`: the physical file, never the loading entry point

The canonicalized **physical file** the content lives in. Project-scope surfaces are repo-relative
POSIX paths with no leading `./`; user-scope and managed-policy surfaces are scope-prefixed
(`user:.claude/CLAUDE.md`, `managed:CLAUDE.md`). A report is then comparable across machines whose
absolute paths differ.

A symlink resolves to its target. **A target resolving outside the target root takes the
scope-prefixed logical form**, not the resolved absolute path. Otherwise one shared rules file
symlinked into several repositories yields a different surface in each, and a suppression recorded in
one is invisible to the rest.

The file that imported the content is a **load edge**, not identity. The harness already emits the
split: an `InstructionsLoaded` hook payload carries the surface alongside the edge it was loaded
through. Pointer: for the payload fields, fetch
[hooks: InstructionsLoaded input](https://code.claude.com/docs/en/hooks#instructionsloaded-input) live.

**`load_path`**, the ordered chain of entry points through which a surface loaded, is carried as a
**non-identity** field for diagnosis, capped at **5 entries** and truncated with an explicit marker
beyond that. Observed import depth is four hops, so the cap admits the real maximum with one to
spare. It is outside the hash because the same file reached through a second import path is the same
content and the same defect.

### `anchor`: content-derived, granularity-discriminated, versioned

**Content-derived, never line-derived.** A line number shifts whenever anything above it changes,
churning the whole report on an unrelated edit. The anchor field name carries its algorithm version:
findings emit **`anchor/v1`**, and two sides compare on the **greatest anchor version both carry**
(Pointer: when changing how anchor versions compare, read SARIF
[§3.27.17](https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html) live).
That is the escape hatch: a later algorithm ships as `anchor/v2` alongside `v1`, and a record written
under `v1` keeps matching until both sides have moved.

Two granularities, discriminated by prefix:

| Granularity | Form | Identity reduces to |
|---|---|---|
| Excerpt | `e:<sha256(normalized_excerpt) truncated to 12 hex>:<n>` | `(surface, anchor, check, claim)` |
| Whole surface | `s:`, bare, no digest | `(surface, check, claim)` |

`<n>` **discriminates identical excerpts within a surface, and it is not a positional ordinal.** A
rule repeated verbatim three times must yield three distinct anchors rather than one collision. But
a 1-based position among the duplicates is the wrong discriminator, because deleting the first
occurrence renumbers the second from `:2` to `:1`, where it **inherits the deleted occurrence's
`finding_id` and any suppression attached to it**. The operator's decision about the text they
removed silently transfers to text they never judged, and the stale entry is never reported stale
because something still matches its key. Insertion has the same shape in the other direction.

So `<n>` is a **stable occurrence discriminator**, derived in full here rather than deferred. An
underspecified derivation is not a weaker contract, it is a different anchor per implementation and
therefore a different `finding_id` for the same text:

```text
<n> = sha256(heading_path) truncated to 8 hex
```

where `heading_path` is the surface's ordered enclosing headings joined by `\x1f`, normalized by the
same v1 rules as the excerpt. That is the same path already carried alongside each site for legibility, now
an identity input. A surface with no heading structure above the excerpt, or no heading concept at all (a
prompt-type hook in JSON), uses the fixed sentinel `\x00`.

**Why the enclosing heading path and not the neighboring text.** A digest over adjacent blocks would
satisfy this thread and violate assertion 1.2 in the same stroke: inserting an unrelated paragraph
directly above a finding would change its neighbors, hence its anchor, hence its `finding_id`,
churning suppressions on edits that touch nothing relevant, which is the failure content-derived
anchoring exists to avoid. The heading path is invariant under insertion, deletion, and reordering of
*content*, and changes only when the document's structure around the excerpt changes, which is a
re-judging event on its own terms. It is also invariant under deleting a duplicate elsewhere in the
surface.

**Two duplicates under one heading path are genuinely indistinguishable, and the contract fails
closed rather than guessing.** No positional scheme can separate them without reintroducing the
transfer bug, so their anchors collide: the finding is reported **once**, the collision is named with
its occurrence count, and **no suppression carries forward across it**. An operator suppressing one
of two identical sentences in one section is making a decision the record cannot faithfully attach to
one of them. Splitting the heading, or making the sentences differ, resolves it in the document where
the ambiguity actually lives.

**A whole-surface finding is content-free by construction**, and that is the point: a finding about a
file *as a whole*, that it should not exist, is unreachable, or duplicates another, must not be
retired by editing a line inside it. SARIF grounds the same decomposition: "If the region property is
absent, the `physicalLocation` object refers to the entire artifact"
([§3.29.4](https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html), verified 2026-07-24; recheck when a SARIF release rewrites the absent-region rule).
The consequence must be stated where an operator will meet it: **an `s:` suppression survives every
edit to the file and does not survive a rename.** A rename is a new surface, so the suppression goes
stale and is re-reported. That is correct, because a renamed file is a decision worth re-judging.

**An `s:` anchor in a two-site finding is a hard error, not a warning.** A pairwise claim asserts a
relation between two pieces of text; with no excerpt on a side there is nothing to show the operator
and nothing to fix, and every contradiction between the same two files would collide on one id.

The heading path is **also** an identity input, via the duplicate discriminator above; its rendered
form (`## Rules > ### Naming`) travels alongside each site for legibility
only. The anchor is what identity compares.

### Normalization, v1

Applied to the excerpt before hashing. Case is **preserved**, because these surfaces carry code and
identifiers.

1. Strip trailing whitespace; collapse internal whitespace runs to one space.
2. Strip surrounding markdown emphasis markers.
3. **Preserve backticks and the text they delimit.** Stripping them would normalize `` `@README` ``
   to `@README`, and literal text quoted *as an example of an import* would then hash identically to a
   real import, and a check about imports would fire on prose describing one.
4. **Strip block-level HTML comments that fall outside a fenced code block.** They are removed before
   the content reaches the model, so hashing them churns anchors over text no check ever saw. Inside
   a fence they are content and are kept.

### Two deliberate divergences from GitHub's implementation

Both are stated here together because they share one premise and one dissent, and reading either
alone makes it look like an ad-hoc exception. **Shared premise:** SARIF's decomposition of a result
into logical location plus partial fingerprints is adopted wholesale. That is where `sites`, the
region/no-region granularity split, and versioned anchor names all come from. **Shared dissent:** the
*input to the hash* is chosen for this corpus, not inherited.

1. **Pairwise identity hashes both sides.** GitHub keys a result on `locations[0]` alone, treating
   any further location as context. For a cross-surface contradiction the second surface is not
   context. It is half of what makes the finding true, and dropping it merges every conflict a file
   has with anything into one identity.
2. **Whole-surface identity is content-free.** CodeQL's `fingerprints.ts` hashes the file's first
   line when no region is available. That gives a file-level finding a content dependency it does not
   have, so an unrelated edit to line 1 retires a suppression about the file's existence.

### `finding_id`

**`sha256` of `check`, `claim`, then each site's `surface` and `anchor` in sorted order, all joined
by `\x1f`, truncated to 16 hex characters.** A finding carries one `finding_id` per anchor version it
emits, named for that version. **A suppression entry's key is the `finding_id` computed over the
anchor versions that entry itself stores**, which is what gives assertion 4.5 a single referent;
1.9's greatest-common-version rule then selects which of a run's ids is compared against it.

### The emitter guard

**Every one of the hard errors above is checked where the record is written, not where it is read.**
A partial artifact is append-only and permanent, and `--resume` and assembly are its only readers, so
a record that violates identity is not a report defect the next run can shrug off: it is persisted
state that nothing downstream can repair.

So the checks run in [`scripts/finding-identity.sh validate-record`](../scripts/finding-identity.sh),
and the write path the skill prescribes is `finding-identity.sh guarded-append`, which runs them and
hands the record to `run-state.sh partial append` only if they pass. **The guard is on the append
path, not beside it**: a guard a lane can complete the documented steps without invoking is a guard
that does not exist. A record failing any check is **refused rather than downgraded**, `guarded-append`
exits 4, and nothing is written:

- `identity` is present and is an object. A finding record with `identity` absent or `null` is
  refused; there is no null identity a later reader could reconstruct.
- `check` is present and non-empty; `claim` is present and matches a claim-id grammar rather than
  free prose, which is 1.3 made mechanical: the id before the first `:` is non-empty, and a claim
  holding whitespace must open with a lowercase id (`a-z`, `0-9`, `.`, `_`, `/`, `-`), then `:`,
  then a bound parameter that starts right after the `:` and may hold spaces. So
  `missing-pattern:Bash(git push --force *)` passes, and one-word-lead prose such as
  `Note: some prose` or `note: some prose` is refused.
- The audit engine copies an audited value as written, so a claim has three allowances. The id may
  hold capitals after its first character, as `effortLevel` does. The id is at most 200 characters,
  and so is a claim with no bound parameter, but a bound parameter, in any lane's claim, has no limit of its own
  and may be blank. And the parameter may start with whitespace after a claim id listed in the script's `VALUE_CLAIM_IDS`, or when
  `check` is `harness-config/audit/H/enum-value`, whose claim id is the setting's own key. The guard
  does not check that the id is a real setting. It reads `claim` and `check` for this, not `lane`, and does not verify which lane wrote the row.
- `sites` is a non-empty array of `(surface, anchor)` objects. **Three or more sites is a hard
  error**, because past two there is no relation the pairwise exemption could be about, only
  independently correctable occurrences the emitter was supposed to split.
- Two sites are accepted **only** when the record declares its claim pairwise; otherwise it is
  refused naming the split.
- An `s:` anchor together with two sites is refused, which is 1.6.
- Every anchor matches the versioned grammar **in full**: exactly `s:`, or `e:` plus 12 lowercase
  hex, a colon, and 8 lowercase hex. A prefix test alone admits `e:garbage`, whose id then derives
  from a string no anchor version can produce, leaving an invalid unstable identity in an
  append-only artifact.
- `record` is `start`, `finding`, `note`, `supersession` or `terminator`. Assembly skips any other
  row, so one is refused instead of going missing from the report.
- A row to append carries `attempt` as an object, `{"lane": <lane id>, "ordinal": <integer of 1 or more>}`, except
  a `supersession`, which names its own lane. Assembly keeps one attempt per lane and drops a row
  with no `attempt`, or with one that is empty, `0` or `false`. It also reads a `[lane, ordinal]` pair,
  and gives any other value that is not an object the row's `lane` and ordinal 0, but no writer emits
  those shapes and the guard refuses them.
- `lane` and `severity`, when a finding or note has them, are non-empty strings that print as something, since the
  report groups and counts by them. A finding's `tier`, when present, is `derived`, `judged` or `delegated`,
  and a terminator's `skipped`, `suppressed` and `inventory` are lists.
- The record is one line of valid Unicode text. Its numbers are finite, and it nests at most 32
  levels, since assembly indents every level it writes. A row of a `--record-file` holds at most 130,000
  bytes, since it travels as one command argument; with a longer one `guarded-append` exits 2 and
  writes nothing.
- The anchor may be spelled `anchor/v1` or `anchor`, and the id `finding_id/v1` or `finding_id`, as
  the audit engine's rows spell it. A record holding both spellings with different values is refused.
- `finding_id/v1` is present and equals the value derived from `check`, `claim`, and the sorted
  sites. A record whose stored id disagrees with its own constituents is refused, since a
  suppression keyed to the stored id would then never match the finding it names.

The guard validates; it does not repair. Splitting a multi-site return, binding a claim id, and
choosing the granularity are the lane's work, and a guard that silently fixed them would hide the
delegate that needs the fix.

### Appending rows from a file

A row that quotes audited text, every engine row included, is never typed into the command, because a
quote in it would end the shell string. Write a judged row to the file with the Write tool, never
with `echo` or a heredoc. Derive its ids the same way: write the quoted text to a file and pass it with
`anchor --excerpt-file` and `--heading-path-file`, and with `finding-id --claim-file` or `group-id
--claim-file` when the claim holds audited text. `--record-file` checks every line first and appends all of them, or none
when one is refused; the refusal names the row.

```bash
jq -c '.findings[] + {attempt: {lane: "config", ordinal: <n>}}' "<findings.json>" >"<run-dir>/config-rows.<held>.<n>.jsonl" &&
  bash "$FI" guarded-append --run-dir "<run-dir>" --record-file "<run-dir>/config-rows.<held>.<n>.jsonl" --epoch "<held>"
```

- **Exit 2:** a usage error, a row over 130,000 bytes, or an append that failed. When stderr says some
  rows landed, or the command was killed, whatever it printed, rerun the lane under the next
  ordinal. If the same command is killed twice, or a row is over 130,000 bytes, which fails again on a
  rerun, record the lane as skipped.
- **Exit 3 (`FENCED`):** as for one record. Stderr says so when later rows did not land.
- **Exit 4:** a row breaks one of the rules above. Nothing was written; fix the lane.

To record a lane as skipped, append this row under the lane's next unused ordinal, with the
reason in plain words. The report lists the reason, and `--resume` runs the lane again:

```json
{"record": "terminator", "attempt": {"lane": "<lane>", "ordinal": <n>}, "state": "open", "verification": "skipped", "skipped": [{"lane": "<lane>", "reason": "<reason>"}]}
```

| # | Assertion |
|---|---|
| 1.1 | For a fixed tree **and a fixed live surface set**, `finding_id` is stable across runs, working directories, operating systems, and path separators. Liveness is named because it can change with no tree change at all, and an identity claim that ignored it would be false the first time a run started from a different directory. |
| 1.2 | Inserting an unrelated paragraph above a finding does not change its `finding_id`. |
| 1.3 | Every emitted finding validates against the report schema. When the invocation that produced it declared a claim-template set, the finding's `claim` id exists in that set and one that does not is a **hard error**. When the invocation declared none, `claim` is the check's own id with no parameters and that catalog is named in the coverage notes. Free prose in `claim` is a hard error either way. That is what stops prose leaking back in. |
| 1.4 | A pairwise finding discovered as (A, B) and the same finding discovered as (B, A) produce one identical `finding_id`. Swapping `primary_site` and `related_site` does not change it either. |
| 1.5 | Reaching a surface through a different import chain changes `load_path` and does not change `finding_id`. A `load_path` longer than 5 entries is truncated with an explicit marker rather than dropped silently. |
| 1.6 | A finding emitted with an `s:` anchor and two sites is rejected as a **hard error**. |
| 1.7 | Editing any line of a surface leaves an `s:` finding's `finding_id` unchanged; renaming that surface changes it. |
| 1.8 | An excerpt reading `` `@README` `` and one reading `@README` produce different anchors. Adding, editing, or removing a block-level HTML comment outside a fenced code block changes no anchor; the same edit inside a fence does. |
| 1.9 | A record carrying only `anchor/v1` still matches a run emitting `anchor/v1` and `anchor/v2`; the comparison uses `v1`, the greatest version both carry. |
| 1.10 | Two identical normalized excerpts under **different** heading paths in one surface produce two distinct anchors, differing in `<n>`. |
| 1.10a | Two identical normalized excerpts under the **same** heading path produce the **same** anchor: the finding is reported once, the collision is named with its occurrence count, and no suppression carries forward across it. Deleting one of them leaves the anchor unchanged. |
| 1.10b | Deleting an identical excerpt under a *different* heading path does not change the surviving one's anchor or `finding_id`, and a suppression keyed to the deleted one is reported stale rather than applied to the survivor. |
| 1.11 | A delegate returning one non-pairwise claim at *n* sites yields *n* findings, each with one site and its own `finding_id`, all carrying one `group`. Fixing one site removes exactly that finding and leaves the other *n*-1 ids and their suppressions unchanged. |
| 1.12 | `group` is unchanged by adding, removing, or fixing any site, and changing or dropping `group` leaves every `finding_id` unchanged. |
| 1.13 | A record with `identity` absent or `null`, with three or more sites, with two sites and no pairwise-claim declaration, with an anchor outside the `s:` / `e:<12hex>:<8hex>` grammar, or with a `finding_id/v1` that disagrees with its own constituents, is refused by the emitter guard and never reaches the partial artifact. The guard sits **on** the append path, so refusal is the only way such a record fails to be written. |
| 1.13a | A record whose `record` is missing or is not one of the five kinds, or that spells one key two ways with different values, or that is appended without a `{lane, ordinal}` `attempt` whose ordinal is 1 or more and is not a `supersession`, is refused the same way. |
