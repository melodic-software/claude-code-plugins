# record

Record one architecture decision into the repository's ADR convention: Steps 1 to 4. The whole input
is the decision text or a file path ([Input contract](../SKILL.md#input-contract)). The default
action.

## Admission test (advisory)

This section is the one statement of the test: callers hand decisions here instead of carrying a
copy ([Related](../SKILL.md#related)), and `audit` checks records against it.

A decision earns a record only when all three parts hold:

1. **A real alternative was weighed.** Without one, the record would say "we did the obvious
   thing".
2. **It is a one-way door** by the [shared definition](../../../reference/one-way-doors.md), or it
   matches an `adr_extra_triggers` entry ([Settings](../SKILL.md#settings)), a decision the team
   treats as one.
3. **Its reason is not visible in the code**, its config, or another live document that is staying: a
   reader sees what was chosen, not why.

A two-way door never earns a record, however surprising it is: its reason belongs beside the code
or setting it explains, or in the pull request. A decision still provisional on a prototype that
has not run fails the test; it becomes eligible once the prototype's verdict confirms it.

When the decision fails the test, say so once, naming the part it fails, and offer to skip. The
human's call wins: if they still want the record, write it. Creating, rewriting, or retiring an
ADR is Tier 3 (requires explicit owner confirmation); never write an unapproved ADR autonomously.

## Life cycle

This section is the one statement of what happens to a record; `audit` and `prune` apply it. Under the
default `adr_retirement`, a record in the folder is in force and git keeps the rest.

| State | Do |
|---|---|
| The decision stands, or a later record already holds the part that changed; its text is stale, layered with amendments, or long | Rewrite it in place, same number and file name: the decision as it holds now, without a part another record holds, sized as [Length](#length) says, with no amendment log |
| The decision changed, in whole or in part, and no record holds the change yet | Write one new record for the whole decision as it now holds. Its `Considered options` (or the convention's equivalent) names the old record by identifier and title and says what was dropped and why. Then [retire](#step-3-retire-a-record) the old one, never leaving it superseded in part |
| Several records are one decision | Rewrite the one that already states it and retire the rest; when none does, write one new record and retire them all. Never join separate decisions |
| It is replaced, gone, contradicted, or fails the admission test | [Retire](#step-3-retire-a-record) it |

A repository's own convention wins where it differs: one that forbids editing an accepted record gets a
new record in place of a rewrite. Any rewrite needs a yes to the new text first.

## Length

Two to four sentences (the situation, the decision, why it won) plus one line per considered option.
Copy the headings of existing records, never their length. Leave out what the code shows: control
flow, constants, file lists, rollout.

## Step 1. Discover the convention

Read `<plugin-root>/reference/adr-discovery.md`
and walk its ladder from the working area up to the repository root, first hit wins.

Emit one paragraph naming the directory, the numbering scheme, the template source (or that there is
none), and any duplicates or shape disagreement observed. That paragraph is the evidence for
everything Step 2 does. When a record already covers the decision, name it and the
[life cycle](#life-cycle) row that applies; a rewrite in place takes the place of Steps 2 to 4 and
changes that one file.

## Step 2a. Convention found

1. Derive the next identifier per discovery's "Inference: numbering" (the directory, its archive folder and its git history). Done when the
   identifier is one no current, archived or deleted record has carried.
2. Derive the filename in the observed form (identifier, separator, kebab-case title, extension).
   Done when it is indistinguishable in form from the records already there.
3. Derive the section set from the template source; absent a template, from the newest records. Done
   when every heading in the set is one the observed shape uses. Do not copy legacy `Status:`,
   `Date:`, or `Supersedes:` headers when no template, directory README, lint, or CI check requires
   them (see discovery's "Inference: shape"); flag legacy headers for cleanup instead. Include
   optional `## Confirmation` when an executable check, linter, schema, or test enforces the
   decision.
4. Re-read the target directory immediately before writing, confirming no record has appeared since
   Step 1 that would change the identifier. Confirm the proposed title, path, and draft with the
   owner (Tier 3) before writing (explicit pre-approval given in the invocation counts as
   confirmation); unattended runs without pre-approval propose the candidate without writing.
5. Write **exactly one** new record after owner confirmation, and report its path. Done when
   `git status --porcelain` shows that one new path and nothing else, until Step 3 or Step 4 runs.
   Keep every section in the derived set, sized as [Length](#length) says.

Outside Steps 3 and 4, do not create, rename, renumber or edit any other file. Report duplicates and leave them
where they are.

## Step 2b. No convention

1. List the rungs searched, so the human can see the search was real and where it stopped.
2. Recommend one shape: `docs/adr/` with four-digit numbering (`0001-short-title.md`) and the
   template the `adr_template` setting resolves, else the bundled
   [`templates/adr.md`](../templates/adr.md): a title, a few sentences of context, decision and why,
   `Considered options` (required when alternatives were weighed), an optional `Consequences`, and
   an optional `Confirmation` linking the enforcing check or test. Name which template it is and
   the layer that supplied it. Offer one or two other shapes beside it, each naming a directory, a
   numbering scheme and a minimal section set.
3. Point at the [upstream template catalog](../SKILL.md#upstream-template-catalog) URL so the human
   can read other templates.
4. Stop. Write nothing: no directory, no file, no placeholder. Done when the report is delivered and
   `git status --porcelain` is exactly what it was before the invocation.

When the human chooses in the same session, create only what they chose (the directory plus the
first record, its sections taken from the chosen template and sized as [Length](#length) says) and nothing else, then run Step 4. A repository's own
convention, found in Step 1, always wins over `adr_template` and the bundled template.

## Step 3. Retire a record

Runs when the new decision replaces an existing record in whole or in part, and from
[`prune`](prune.md) for each record the person accepts.

**Reasons with no other home.** For a record with no successor, look for each reason it gives that
still holds in the code, its config and live documents. Propose moving a reason found nowhere else, in
one sentence, to a named live file: beside the code, or in the document that owns the rule. A file
that is itself a retire candidate is not a home.

**Citation sweep.** Every retirement path runs it, whatever `adr_retirement` says: `delete` and
`archive` break a path citation, and `supersede` leaves a citation naming a decision no longer in
force. Search tracked files with `git grep -n` for the old record's identifier, in each form the
records and existing citations use (`ADR 7`, `ADR-007`, `0007`), and for its filename; report the
patterns searched. Skip the old record itself and the new record's line naming it. List each hit as
`file:line` (code, docs, skills, other records) with one proposal: point it at the new record's
identifier or path, or drop it when there is no new record or the line only made sense with the old
decision. List a changelog or release-note hit as keep: it is history. List a hit that does not
refer to the record, such as another numbered series (a database migration `0007_...`), as not a
citation, with no edit. Two more searches complete it:

- **Tests and checks.** A test, lint or CI step that reads the record's text, requires its file, or
  requires numbering without gaps fails once the record is gone. Propose asserting against the live
  document or code that owns the rule, or accepting gaps, and make that edit before the retirement.
- **Sibling repositories.** For each other repository of the same owner, search for the filename and
  for this repository's name beside the identifier, since a bare `ADR 7` there is that repository's
  own record: in a local clone, `git -C <root> grep -n <pattern> origin/HEAD`, else
  `gh search code --owner <owner> <filename>`. Those hits are edited in their own repository's change,
  never here. Name each repository that could not be searched.

Done when every hit carries a proposal, a keep or a not-a-citation, or the report says the search
found none.

1. Name the old record, its new record or none, the resolved `adr_retirement` and its layer, what that
   will do to the old file, each reason to move with its file, and the citation sweep's hits with their
   proposals. Ask; one yes covers that record's retirement and the edits listed for it. Act only on a
   yes; on a no, leave them and say so. Done when the person has answered.
2. Move the reasons, edit each proposed line as proposed and nothing else in those files, then retire
   the record. Done when those edits and the one change below are on disk:
   - `delete`: remove the file. Its number is never reused (discovery's numbering rule).
   - `supersede`: set the old record's status to superseded by the new identifier, in the words and
     form the existing records use; edit only that status. Retiring a record with no new record
     (from `prune`), use the convention's word for a withdrawn record. When the records carry no
     status, or no such word, say so and ask for the wording; never invent one.
   - `archive`: move the file, name unchanged, to the ADR folder's archive folder. When none exists,
     ask where it goes, default `archive/` inside the ADR folder (`docs/adr/archive/` for
     `docs/adr/`); once it exists, its existence is the answer.

Done when `git status --porcelain` shows the new record, the retirement and the listed edits, and
nothing else.

## Step 4. Offer a pointer comment

After a record is written, offer one pointer comment at the module or line the decision governs: one
line in that file's comment syntax, citing the record in the form the repository's records and
citations already use (its identifier, or its path), and no restated reason. Write it only after a
yes; never add one unasked. The citation sweep finds it when the record is retired, so the pointer
does not outlive its record. `/code-tidying:remove-comments` (if enabled) keeps such a pointer. Done
when the pointer is written or declined.
