# Apply Mode: Full Rename Workflow

## Contents

- [Inputs](#inputs)
- [Workflow (7 phases)](#workflow-7-phases)
- [Special cases](#special-cases)
- [Hand-off summary](#hand-off-summary)

Apply mode performs the complete rename in one invocation: sweep → triage → user confirmation → Edit → re-sweep → handoff.

Preview mode is the same workflow with the Edit phase replaced by "report planned edits", for a user who wants to see exactly what would change first.

## Inputs

| Form | Behavior |
|---|---|
| `/docs-hygiene:rename-references <old> to <new>` | Apply mode: full pipeline through Edit + re-sweep |
| `/docs-hygiene:rename-references preview <old> to <new>` | Preview mode: same pipeline, planned edits reported instead of applied |

The natural-language parser per `SKILL.md` accepts `to`/`→`/`->`/`into` separators. Multi-word old/new is fine. Path renames (`a/old.md` to `a/new.md`) trigger extra path-form patterns.

## Workflow (7 phases)

### Phase 1: Detect

Parse the rename pair `(old, new)` from arguments. If parse fails, abort with parser examples from `SKILL.md`. Validate:

- `old` and `new` are non-empty
- `old != new`
- Path forms have matching extensions (warn if `a/old.md` to `a/new.txt`)

Then resolve the **rename mode** per [patterns.md](patterns.md) "Phase 0b" and its selection
ladder. Apply mode must resolve it before Phase 2, because it decides both how residue is bucketed and
what Phase 6's actionable count means, so an unresolved mode makes the completion check
undefined.

### Phase 2: Survey

Identical to audit-mode Phase 2: run all patterns from [patterns.md](patterns.md) in parallel through the Grep tool with its regexes, aggregate into match list, apply auto-exclusions. Reading files one by one is not a sweep; Read a file only to confirm a Grep hit in context, or before editing it.

### Phase 3: Triage

Classify per [triage.md](triage.md) into Certain / Chain-context / Ambiguous / Excluded buckets; for a glossary-driven rename, the stored-value, user-facing-copy and ADR-file-name hits of [triage.md](triage.md) "Special case: Glossary-driven renames" come out first, never enter a bucket that edits, and are recorded as spans.

### Phase 4: Confirm

Present bucket counts via the report template from [triage.md](triage.md) "Reporting bucket counts." Then gate the proceed/abort decision via `AskUserQuestion`.

Per-bucket confirmation flow:

**Certain bucket:**

- No per-bucket `AskUserQuestion`: once the proceed gate passes, auto-apply (these forms have empirically near-zero false-positive rate)
- Report, in the bucket-count summary before the proceed gate: count + 1-2 example matches, and how to review the bucket one by one instead (answer the proceed prompt with "review Certain one-by-one", and each Certain match then goes through the Ambiguous bucket's per-match format below, before the Chain-context flow, with its third option scoped to this bucket: "skip remaining Certain"), per [triage.md](triage.md) "Bucket 1"

**Chain-context bucket:**

- Show count + matches grouped in batches of up to 10 with 2-line context per match
- `AskUserQuestion`: "Apply N chain-context matches?" with options "auto-apply all", "review one-by-one", "skip bucket"
- Default: review one-by-one (chain prose drift in user-facing docs is loud and embarrassing)

**Ambiguous bucket:**

- Show each match individually with 3 lines of surrounding context
- `AskUserQuestion` per match: "Rename this?" with options "rename this", "skip this", "skip remaining ambiguous"
- Always one-by-one, because batched confirmation defeats the safety purpose

**Record every decline as a confirmed skip, keyed by `(file, line, start, end)`.** "skip bucket",
"skip this", "skip remaining Certain" and "skip remaining ambiguous" each produce skip records for the matches they cover.
Phase 6 subtracts those spans from the actionable count. Without the record the same declined
match re-enters Outcome B on every re-sweep and the loop cannot terminate. See Phase 6.

If user picks "abort" at any prompt, halt and report partial state: the edits earlier Phase 5 passes applied (none on the first pass; an Outcome B or C loop-back returns here after edits).

### Phase 5: Apply

For each accepted match (from Phase 4 user confirmations):

- Use Edit tool with exact old/new substitution
- For matches where the form requires partial replacement (e.g., chain prose `→ confirm →` becomes `→ verify →`), construct precise old_string and new_string
- Idempotency: running twice is safe. Call Edit with `replace_all: false` so each call changes one instance; re-sweep catches anything missed. **Pointer**: for the Edit tool's parameters and defaults, fetch [Edit tool behavior](https://code.claude.com/docs/en/tools-reference#edit-tool-behavior) live.

**Edit ordering for overlapping renames:**

If `old` is a substring of `new` (e.g., `test` to `test e2e`), apply most-specific match first to prevent double-edit. Track edited ranges per file to avoid re-matching.

**Path renames (Form 3):**

If args were path forms (`a/old.md` to `a/new.md`), the actual file rename is out of scope (that's `git mv`). This skill only updates *references* to paths in other files. Report clearly so the user runs `git mv` separately if needed.

**Preview mode:** instead of calling Edit, render the planned diff per file:

```text
File: <path>
- <line N>: <old line content>
+ <line N>: <new line content>
```

Then exit. Do not proceed to Phase 6.

### Phase 6: Re-sweep

Re-run Phase 2 (survey) with the same pattern library and `<old>`.

**"Count" here means the actionable count**: the survey result after applying both
[patterns.md](patterns.md) "Phase 0" precedence and "Phase 0b" container-rename mode. Under a
container rename the bare-token residue is deliberately left unrenamed (ordinary use of the word,
not a reference), so those lines match `<old>` forever. Counting them raw means the completion
check can never reach zero and Outcome B loops indefinitely. Residue does not count toward
completion; report it in the Phase 7 summary as the same aggregate the audit reports.

**A deliberate skip is not actionable either. Track skips and subtract them.** Every Phase 4
"skip this" / "skip bucket" answer leaves a real match in place on purpose, and container mode
makes that routine: it demotes Forms 4–12 to Ambiguous, so an unrelated `context.timeout` reaches
the user as a per-match prompt and the correct answer is to skip it. Counting a confirmed skip as
actionable re-presents the same match at Outcome B forever, leaving only two exits, rewriting a
known false positive or aborting with a partial result: the same non-terminating loop the residue
rule closes, reached through the other door.

**Glossary report-only spans are not actionable either.** The stored-value, user-facing-copy and
ADR-file-name spans Phase 3 recorded for a glossary-driven rename are subtracted from the actionable count the
same way, and listed in the Phase 7 summary on their own lines, apart from residue and skips.

So Phase 4 must record each skip as `(file, line, start, end)`, the same occurrence key
precedence and dedup use, and Phase 6 subtracts those spans from the actionable count. Two
constraints on the record:

- **Key it by span, not by file or by form.** Skipping one occurrence is not consent to skip a
  second one on the same line; the user answered about a specific reference.
- **Remap the stored spans as Phase 5 applies edits. A span recorded pre-edit does not survive
  the edit.** `<old>` and `<new>` are different lengths in the general case, so applying an
  accepted occurrence shifts every later occurrence on that same line by
  `len(<new>) - len(<old>)`. On `/plugin configure <old>@<marketplace>; use <old>.timeout` the accepted Form 13
  match moves the skipped Form 12 match's columns, the Phase 6 rescan reports different
  `(start, end)`, the stored span fails to subtract, and the user is prompted for the deliberate
  skip again: the same non-terminating loop, defeated by the bookkeeping meant to close it.
  After each Edit at `(line, start, end)`, add the delta to the `start` and `end` of every stored
  skip span, and every glossary report-only span, on that line whose `start` is greater than the
  edited `start`. Spans on other lines
  and earlier spans on the same line are unaffected, because a rename replaces in place and adds
  no lines. Carry the matched snippet alongside the span and treat a snippet mismatch after
  remapping as a bug to report, not a skip to silently drop.
- **A skip is scoped to the sweep that asked.** If Phase 6 discovers a new form (Outcome C) and
  the library is extended, re-ask rather than carrying the old skip across a changed question.

Report skips in the Phase 7 summary as intentionally preserved. Never fold them into the
residue aggregate: residue was never proposed, a skip was proposed and declined.

Three possible outcomes:

**Outcome A, actionable count == 0:** run the completion check in [audit-modes.md](audit-modes.md) "Audit Orphans", then proceed to Phase 7. Deliberate skips and
residue may both be non-zero here; that is completion, not a partial result.

**Outcome B, actionable count > 0, all in already-triaged buckets:** Phase 4 user choices missed some matches. Re-present bucket counts and re-confirm. Loop back to Phase 4. **Confirmed skips are excluded before this test**, so a match the user declined never re-enters the loop.

**Outcome C, actionable count > 0, new pattern form not in library:** Phase 6 pattern-library-evolution trigger. Stop. Do not silently apply.

Pattern evolution protocol:

1. Report the new form to user with example match
2. Document the pattern in [patterns.md](patterns.md) with all 5 fields (form name, regex, triage default, example, false-positives)
3. Re-run sweep with extended pattern library (back to Phase 2)

An installed plugin is replaced at the next update, and an edit to its `patterns.md` goes with it. There, write the entry in the working notes for this run, sweep with it, and offer to file it as an issue on the marketplace repository.
That repository is public. Give the regex and a made-up example, without paths, names or quoted text from the user's repository, and show the user the exact title and body before you file it.

Ask user before automatic re-iteration; they may want to inspect manually first.

### Phase 7: Hand off

When Phase 6 reports an actionable count of 0:

1. Summarize what changed:

   ```text
   Rename complete: <old> → <new>

   Edits applied:
   - <file>: <count> changes
   - <file>: <count> changes

   Total: <N> matches across <M> files.
   Excluded: <K> plan-doc/historical/memory paths (preserved).
   Bare-token occurrences left as ordinary use (container-rename mode): <R>.
   Skipped at your confirmation: <S>.
   ```

   Emit the `<R>` line only under container-rename mode, and only when `<R>` is non-zero.
   It keeps completion from reading as a raw-zero sweep when residue was deliberately
   preserved. Omit it entirely for an identifier rename, which has no residue concept.

   Emit the `<S>` line whenever `<S>` is non-zero, in either mode, and keep it separate from
   `<R>`: residue was never proposed, a skip was proposed and declined. Collapsing them hides
   that the user made a decision, and a reader checking why a surviving `<old>` was left alone
   needs to know which of the two it was.

   For a glossary-driven rename, end the summary with the layer rows from
   [triage.md](triage.md) "Reporting bucket counts".

2. Suggest follow-up per `../SKILL.md` "Skill chaining":

   - Always: run the consuming repository's verification workflow (build + test + lint) to confirm no semantic regression
   - If user is mid-implementation under another skill or plan: return control to that flow
   - Do not `git add`/`commit`/`push` automatically. Report status only, because the consuming repository's own commit policy governs.

## Special cases

### Self-reference exclusion

The active plan/work-notes document records the rename, so both `<old>` and `<new>` appear in scope tables, success criteria, and decision logs. Auto-excluded. Apply mode rejects `--include-plan-docs` with an explicit error (see [audit-modes.md](audit-modes.md) "Override flags"); inspect via audit modes instead.

### Idempotency under partial completion

If Edit phase is interrupted (user cancels mid-flow, tool error), partial edits remain in the working tree. Re-invoke `/docs-hygiene:rename-references <old> to <new>` to resume: the survey finds only remaining matches, and re-applying succeeds because each Edit is targeted.

### Concurrent session conflicts

If an Edit call fails because another session changed the file, abort and report the conflicting file. User resolves manually before re-invoking. **Pointer**: when judging what the Edit tool checks before an edit applies, fetch [Edit tool behavior](https://code.claude.com/docs/en/tools-reference#edit-tool-behavior) live.

### Word-boundary trap

Bare-token Form 2 uses `\b<old>\b`, so `confirm` does not match in `confirmation`. Slash-token Form 1 uses `\B/<old>([^\w-]|$)`, so `/confirm` matches but not `path/confirm` (slash is path separator, not skill prefix).

**A word boundary is not enough on the trailing side.** `\b` treats a hyphen as a boundary, so `\B/<old>\b` matched `/confirm-changes` as well as `/confirm`, and Form 1 auto-applies. Slash-command and container names are kebab-case, so this fires constantly; the consumed `([^\w-]|$)` terminator rules it out. Forms 3, 13, 14 and 15 exclude an adjacent hyphen for the same reason.

### Frontmatter multi-line

Form 7 (frontmatter chain string) uses `multiline: true` on the Grep tool because YAML description strings can span lines:

```yaml
description: "Long description with → confirm →
  chain on second line"
```

Without multiline, this would be missed.

### Empty Certain bucket but full Chain-context

Common when the rename is purely conceptual (chain ordering changed but no token rename happened). Verify with user that the rename pair is correct; chain-context-only matches often signal the user wants a semantic refactor, not a text rename.

## Hand-off summary

Default handoff after success:

```text
Rename `<old>` → `<new>` complete.
- Phase 5 applied <N> edits across <M> files
- Phase 6 re-sweep: 0 actionable stragglers
- Excluded <K> plan-doc/historical/memory paths (preserved by design)
- Left <R> bare-token occurrences as ordinary use of the word (container-rename mode; omit this
  line for an identifier rename or when <R> is 0)
- Skipped <S> matches at your confirmation (omit when <S> is 0)

Next: run your verification workflow (build + test + lint) to confirm no semantic regression.
```

The `<S>` line is not optional formatting. "0 actionable stragglers" is true after a skip and
still misleading on its own: the run preserved stale occurrences by request, and a reader who
sees only the zero cannot tell that from a sweep that found nothing. Same reason `<R>` exists,
different fact: residue was never proposed, a skip was proposed and declined, so the two stay on
separate lines in both this template and the Phase 7 summary.

User decides whether to commit immediately or continue work first (the consuming repository's own commit policy governs).
