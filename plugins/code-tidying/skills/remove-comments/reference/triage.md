# The three-way triage

Every comment in scope gets exactly one class, and every class has a treatment on **both** sides of
its test. A comment that fails class C's test is deleted, not kept for want of a branch. On a data
or config file (TOML, YAML, JSON) class B is empty by construction, because such a file has no
naming or structure channel to dissolve a comment into; the triage there is class A or class C only.

The classes have **different tests**: class A is judged on information content, class B on
expressibility, class C on necessity. Conflating them applies the wrong treatment. The classic
failure is deleting a class-B comment as if it were class A: that destroys information the code was
supposed to absorb first.

## Class A, zero or negative information: delete outright

The comment adds nothing beyond the adjacent code, or is actively wrong.

- Restates what the line visibly does (`// increment counter` above `counter++`)
- Narrates the obvious flow of a block the reader can see
- Obsolete: describes behavior the code no longer has, including a class-C claim the re-check
  below finds the current code contradicts
- Commented-out code (version control owns history)
- A comment on unreachable code; the code itself goes to `/code-tidying:audit-dead-code`
- A section divider (`// ===== Helpers =====`)
- A file-level summary block that lists everything the code below does: it goes stale on the first
  edit and nobody reads it
- Names where the block came from or when it was added (git history owns origin)
- Describes the change rather than the code (`// Updated to use the new API`, `// Now handles
  null`, `// NEW:`): its explanation belongs in the commit message

Deletion is the complete treatment: no refactor needed, no information lost. This class overlaps
the residue shapes of `/code-tidying:remove-comments audit`
([../actions/audit.md](../actions/audit.md#residue-shapes-and-treatments)); when that audit has already produced findings, its
Tier 1 rows are class-A input here.

**Carve-out for issue references.** A comment is class A on the ticket-back-reference shape only
when the reference is its **whole content**. An issue reference that is a citation inside a
rationale sentence stays with the sentence and takes that sentence's class. An ADR
pointer ([safety.md](safety.md#adr-pointers)) is not a ticket back-reference: it names a record a
reader can open in the tree, and it is class A only when that record is missing. With its record
present it is class C, which `necessary` and `none` delete.

## Class B, real information the code could carry: refactor, then delete

The comment compensates for a naming or structure deficiency. The information is real; its
location is wrong. Treatment order is fixed: move the information into code via a
behavior-preserving refactoring (the named moves in
[dissolving-moves.md](dissolving-moves.md)), verify, and only then delete the comment, following
Fowler's "first try to refactor the code so that any comment becomes superfluous."

Signals: the comment names what a block does (extract it), what a vague identifier means (rename
it), what a bare literal is (name the constant), what state must hold (assert it).

Deleting a class-B comment without the refactor is the information-destroying failure this
ordering exists to prevent. Whether the refactor applies depends on its tier in
[safety.md](safety.md): a function-local rename applies behind the token proof even with no tests;
an additive move needs a discovered test net; an interface-creating move needs the net and is
proposed first. When the tier's gate does not pass, the item is **proposed**, and the comment stays
until the proposal lands.

## Class C, information code cannot express: earn-its-keep, keep terse

A comment survives only if **all three** hold:

1. **Inexpressible**: the information cannot be carried by names, structure, types, or an
   assertion: why/rationale, a constraint from outside the code, a warning, a contract detail
   (units, invariants, side effects, boundary conditions), negative information ("this is NOT
   thread-safe").
2. **Load-bearing at the point of reading**: a future editor risks a bug or misuse without it,
   *at this location*. Rationale discoverable from context or version control does not need
   restating here; a constraint whose violation silently breaks something does, because blame
   trails are fragile across refactors.
   **Decide this on evidence, not impression.** Step 5 of the workflow runs
   `git log -L <start>,<end>:<file>` over the comment's own lines (or `git log -S` on a distinctive
   phrase) and checks the repo's ADR or decision-log directory where one is declared. A rationale a
   reader would find there **fails** this criterion; one absent from both, or whose commit trail
   restates only what the diff already shows, **passes**. History that cannot be read (shallow
   clone, unreadable blame) is recorded as unavailable and the comment is kept. Note the carve-out
   in the sentence above is about *constraints*, not rationale: a silent-breakage constraint is
   restated here even when history also carries it, and rationale gets no such exception.
   An ADR pointer ([safety.md](safety.md#adr-pointers)) **passes**: it carries no rationale, and the
   record it names existing is its purpose, not a reason to delete it. A comment that restates the
   record's reason is rationale and takes this test.
3. **Within the line budget.** The exempt-surface list in [safety.md](safety.md) is checked
   **before** the budget, and it wins outright: an exempt comment is never measured against
   `class_c_max_lines` and is never rewritten to fit it, at any length. Only a comment that has
   cleared the exempt check is held to `class_c_max_lines` (default 2, resolved per
   [Settings](../SKILL.md#settings)). Over budget, the treatment is Henney's second verb, *rewritten*: keep
   the durable constraint in one or two lines, stage the narrative for the commit message
   ([safety.md](safety.md)), delete the rest. A genuinely load-bearing multi-line contract (a regex
   explanation, a concurrency invariant, a rejected-alternative record paired with a regression
   test) may exceed the budget when the report says why in one line **for that comment**, naming
   it by file and line. A single reason covering a category, a file, or a batch does not satisfy
   this and does not license the keeps under it: naming every comment is the cost that keeps the
   exception rare. Several comments in one file that share one reason may be reported under that
   reason once, provided the group **enumerates every member by file and line**; the sentence is
   what may be written once, never the naming. What never survives is length spent on
   justification narrative. `safe` proposes the rewrite; `necessary` rewrites only a keep on its
   list and deletes the rest, and `none` keeps nothing here.

**Re-check the claim before the criteria.** A class-C comment that states a fact about the code (a
constraint, a warning, a contract, a thread-safety or ordering claim) is checked against the code it
describes before any criterion runs. The test is whether the claim is true of the code today, which
criterion 2 does not ask: criterion 2 asks only whether the reasoning can be found elsewhere.

- **Contradicted by the code**: the comment is obsolete, class A. The report names the lines that
  contradict it, and the deletion carries the same COMMENT-ONLY proof as any class-A deletion. A
  `# never called concurrently` above a function the code now calls from a worker pool is this case.
- **Not settled by reading the code**: the claim concerns history, an outside system, or a caller
  out of scope. Use `/discovery:trace-intent` for the function or variable the comment names, when it is among the available
  skills. When it is not, or its answer is open, the re-check does not remove the comment and the
  report marks the claim unverified.
- **Confirmed or not contradicted**: the criteria below decide as usual.

**Trace a thin claim before judging it.** A comment that leans on emphasis instead of evidence
(`IMPORTANT`, `do not remove`, `too risky`, `fine for now`, or a long justification) is a prompt
to look, never a reason to keep. Read the code around it; when that does not settle the claim,
trace the symbol or call it names to its definition and its callers. The claim holds only when it
is true of today's code on a path that still runs.

- Contradicted, or about a path nothing reaches: class A, obsolete, in every posture.
- Under `necessary`, it stays only when the resolved keep list applies and the traced claim holds;
  otherwise it is deleted with a reshape flag naming the symbol it guards. Under `none` only the
  floor keeps it. A claim the trace leaves open counts as not holding under both.
- Under `explanatory`, a claim the trace confirms or leaves open goes on to the criteria.

An unverified claim is not exempt from the criteria. It goes on to them like any class-C comment,
so under `explanatory` a rationale that fails criterion 2 is still deleted; the re-check only adds a
route to class A and never keeps a comment the criteria would remove.

Under `necessary` and `none` the keeps listed in `SKILL.md` that state a fact about the code take
the same re-check; a contradicted keep is obsolete, and under `necessary` a keep stays only when it
meets every condition its entry in the resolved keep list sets.
The mode still decides what is applied: `safe` applies the class-A deletion, and
`report` proposes it.

**When the test fails.** A comment that passes criterion 1 and fails criterion 2 is **deleted**
under `explanatory`, behind the same COMMENT-ONLY token proof class A uses, with its narrative staged
first per [safety.md](safety.md). It is not reclassified as class A, since class A is redundancy
with code that is present and this comment is not redundant, and it is not kept for want of a branch.
Criterion 3 has its own treatment, the rewrite above; only criterion 2 sends a comment to deletion.

Under `safe` this deletion is **proposed, never applied**. That mode applies class-A deletions only, and a comment that reached this branch is class C whatever its
test returned. What the run may apply is set by the mode, never by a verdict reached inside it.

Under `necessary` and `none` the criteria are not what decides. The posture's keep list does
(`SKILL.md`, Postures): the floor stays, and above it public-API doc comments under `none` and the
resolved keep list under `necessary`; every other comment here is staged and deleted behind the same token proof, recoverable
rationale or not. Criterion 2 is not evaluated for them, since its answer changes nothing.

**Whole-file verdict.** Where the majority of a file's class-C comments carry contract, negative, or
operational information, the file is contract-heavy rather than over-narrated. The report states
that verdict once for the file, with the count of contract-carrying comments that produced it, and
criterion 3 is suspended for that file: no comment in it is rewritten to fit `class_c_max_lines`.
Three limits hold the verdict to what it is. It is reached by that majority test and reported with
its count, never asserted, and below the threshold it does not exist: the per-comment escape clause
above is the only route, and a whole-file claim never stands in for it. It suspends criterion 3
alone, so criterion 2 still runs on every class-C comment in the file and a rationale recoverable
where a reader would look is still deleted or proposed for deletion. And class A and class B are
untouched; the suspension is of the budget, not of the triage.

A rewrite is an edit with a gate: the comment's replacement text is checked by
`change-shape.py` like any deletion (COMMENT-ONLY, since only comment tokens changed), and the
original wording is staged before the deletion is final.

**Justification routing.** Rationale defaults to routing out of code, to a commit message, a PR
description, or an ADR, with a terse in-code why as the legitimate remainder. A lengthy why-comment is
treated as: extract the durable constraint into a one-liner (if there is one), stage the narrative
as a proposed commit-message block in the run's output, delete the rest. The staging happens
before the deletion is final. See [safety.md](safety.md).

## Doc comments

- **A doc comment that is a public API contract is exempt**, in every posture; `none` proposes
  deleting one that only restates its signature. The contract is with callers outside the
  repository, including external API docs, schemas, or published package help produced by a
  configured generator, and an export keyword alone does not show that it applies:
  [keep-list.md](keep-list.md) says how to tell when it is unclear.
- **Every other doc comment**, on an exported name or a private one, gets the same three-way triage as any comment: one that
  restates the name and parameters is class A/B; one carrying a real contract (constraints, units,
  side effects, surprising behavior) is class C. A Python docstring is a string, not a comment, so
  deleting a module or class-free function docstring carries DOCSTRING-ONLY in place of
  COMMENT-ONLY, and deleting a class or method docstring is a proposal ([safety.md](safety.md), tier 0).
- **`doc_scope` and `doc_max_lines`**, when a team or org file sets them, narrow both bullets above
  under `necessary` and `none`: a doc comment outside the scope is deleted, also on an exported
  surface, and a longer one is cut, in a Python docstring only as a proposal ([safety.md, Doc-comment limits](safety.md#doc-comment-limits)).

## Worked examples

| Comment | Class | Treatment |
|---|---|---|
| `// loop over users` above a `foreach` | A | Delete |
| `# TODO remove this later` (no issue) | A | Delete (a `TODO(#123)` is exempt) |
| `// ===== Helpers =====` | A | Delete |
| A file header listing everything the code below does | A | Delete |
| `@param userId - the ID of the user` on a name with no caller outside the repository and no configured external doc or schema generator | A | Delete (exempt only as a public API contract, see Doc comments) |
| `// Step 1: parse input` inside a long function | B | Extract Function `parseInput`, test, delete |
| `// check if the order qualifies for the discount` above 6 lines of conditions | B | Extract Function `QualifiesForDiscount(order)`, test, delete |
| `// 86400 = seconds per day` | B | Replace Magic Literal `SecondsPerDay`, delete |
| `// items must stay sorted; binary search below depends on it` | C | Keep (constraint, load-bearing, terse) |
| `// we retry twice here because the upstream 502s on cold start`, and the commit that added it says exactly that | C, criterion 2 fails | Stage the narrative, delete behind the COMMENT-ONLY proof (recoverable where a reader would look) |
| `// this is NOT thread-safe; callers serialize`, recorded nowhere else | C | Keep (negative information, load-bearing and terse: not exempt, but it passes the test) |
| `# Idle timeout: https://vendor.example/limits#idle`, and the source confirms it | C, cited outside constraint | Keep under `necessary` (the keep list); delete under `none`; under `explanatory` the earn-its-keep test decides |
| `# The gateway closes idle sockets at 60s, so the keepalive is 45s`, with no link | C, uncited | Under `necessary`, stage and delete, and list it as an uncited outside constraint; under `explanatory` the earn-its-keep test decides |
| `# See docs/adr/0042` at a module header, and `docs/adr/0042-*.md` exists | C, ADR pointer | Keep under `explanatory`; delete under `necessary` and `none` |
| `# See docs/adr/0042: retries stay at two because the upstream 502s on cold start` | C, rationale | The ordinary rules: under `explanatory`, criterion 2 fails (the ADR holds it), so stage and delete; under `necessary`, off the keep list, so stage and delete |
| `# Exit codes:` / `#   2  usage error` in a script's opening header, and the script exits 2 on bad arguments | C, exit-code list | Keep under `necessary` (the keep list); delete under `none`; under `explanatory` the earn-its-keep test decides. The header's other prose is judged on its own |
| 12-line comment explaining why approach X was chosen over Y | C, criterion 3 fails | Extract any durable constraint to one line; stage the narrative for the commit message; delete the rest |
