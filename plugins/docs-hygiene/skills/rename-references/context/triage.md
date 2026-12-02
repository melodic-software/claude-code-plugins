# Triage: 3-Bucket Classifier

## Contents

- [Bucket 1: Certain (auto-apply candidate)](#bucket-1-certain-auto-apply-candidate)
- [Bucket 2: Chain-context (review-recommended)](#bucket-2-chain-context-review-recommended)
- [Bucket 3: Ambiguous (mandatory per-match confirmation)](#bucket-3-ambiguous-mandatory-per-match-confirmation)
- [Special case: Rename-documenting plan docs](#special-case-rename-documenting-plan-docs)
- [Special case: Frozen historical records](#special-case-frozen-historical-records)
- [Special case: Glossary-driven renames](#special-case-glossary-driven-renames)
- [Special case: Memory entries](#special-case-memory-entries)
- [Reporting bucket counts](#reporting-bucket-counts)

After running the pattern library from `patterns.md`, put every match into one of three buckets.

## Bucket 1: Certain (auto-apply candidate)

Match patterns where the rename intent is unambiguous regardless of surrounding context.

**Bucket criteria:**

- Form 1: slash-prefixed token (`\B/<old>([^\w-]|$)`): slash-tokens are skill names by convention, virtually never an English word with a leading slash. The trailing class excludes a hyphen, so `/context` does not match the unrelated `/context-usage`; a bare `\b` would, and this bucket auto-applies
- Form 3: path references (`context/<old>.md`, `skills/<old>/`, and a container-root segment
  ending in the token, `plugins/<old>`): paths are inherently specific
- Form 8: frontmatter glob set (`{a,b,<old>,c}`): brace enumeration is a glob construct, not English prose. **Identifier mode only:** under container-rename mode Form 8 falls outside the Certain-eligibility allowlist and demotes to Ambiguous, as does Form 12. A glob set and a dotted key both prove the token is an identifier, which is not what a container rename is asking (`patterns.md` "Phase 0b")
- Forms 13–15 (container-position), but only the alternatives their own form rates Certain.
  Form 13's management-verb alternative, a Form 14 title in a container-owned file with an
  uncommon token, a Form 14 manifest/catalog `name` declaration (exempt from the scope rule), and
  Form 15 where the token is not a common noun. The demoted alternatives land in Bucket 2 or
  Bucket 3 below; `patterns.md` "Phase 0" carries the per-alternative table

**User flow:** no per-bucket question: once the proceed gate passes, auto-apply the bucket (in preview mode, list it in the planned edits). The bucket-count report below gives the count, 1-2 example matches, and how to review the bucket one by one instead: answer the proceed prompt with "review Certain one-by-one", and each Certain match then goes through the Ambiguous bucket's per-match format, before the Chain-context flow, with its third option scoped to this bucket ("skip remaining Certain").

**Why default-apply:** these forms have near-zero false-positive rate empirically, so treating them as ambiguous burdens the user without value.

## Bucket 2: Chain-context (review-recommended)

Match patterns where rename intent is highly likely given surrounding context, but verification is cheap and a wrong rename in chain prose is costly (workflow documentation drift).

**Bucket criteria:**

- Form 4: chain prose forward (`(?:→|->|,| and | then )\s*<old>\b`): plausibly a rename target if neighbors are also identifiers
- Form 5: chain prose backward (`\b<old>\s*(?:→|->|,| and | then )`): same
- Form 6: numbered table row (`| <N>. <old> |`): workflow step tables
- Form 7: frontmatter chain string, when token appears alongside other workflow tokens
- Form 9: PascalCase comma-list, meaning comma-separated capitalized identifiers
- Form 10: cross-skill mode reference (`/<other-skill> <old>`): references to a mode of another skill
- Form 13's **bare qualified-id** alternative (`<old>@<slug>`, no management verb in front): the
  shape cannot separate a marketplace-qualified id from a dotless email address, and Certain
  auto-applies, so this is where it belongs. `patterns.md` "Form 13" owns the rationale and the
  promotion test

**Refinement: neighbor-aware classification.**

For chain forms (4, 5, 6, 9), check whether at least one neighboring token (within 5 chars before or after the separator) matches a known skill or command name in the consuming repository (e.g., `name:` frontmatter across `.claude/skills/*/SKILL.md`, installed plugin skill listings). If yes, promote confidence: these are workflow chain references, near-certain rename targets. If no, demote to ambiguous.

**Form 13's qualified-id alternative uses its own promotion test, not the one above.** It has no
separator and no chain neighbors, so the 5-char skill-name check does not apply to it. Promote it
to Certain only on the single per-occurrence signal `patterns.md` "Form 13" names: the occurrence
is a key in an `enabledPlugins` / `pluginConfigs` map. A management verb elsewhere on the line does
not promote it: the verb may govern a different plugin entirely, and one that governs this
occurrence is already Certain under the management-verb alternative. **A failed promotion leaves it at
Chain-context; it does not fall through to Ambiguous** the way a chain form does. Chain-context is
this alternative's floor, because the form is high-recall and its risk is auto-application, not
misclassification.

**User flow:** present matches in groups of up to 10 with 2-line context per match. Three options via `AskUserQuestion`: "auto-apply all", "review one-by-one", "skip bucket".

**Why not auto-apply:** chain prose appears in user-facing documentation (CLAUDE.md, AGENTS.md, README files), where a wrong rename in a workflow diagram is loud and embarrassing; one round of confirmation costs much less.

## Bucket 3: Ambiguous (mandatory per-match confirmation)

Match patterns where the token is a common English word and surrounding context doesn't strongly disambiguate. These are the highest false-positive vector.

**Bucket criteria:**

- Forms **14 and 15** (container-position) when the matching form's own scope rules demote it: a
  Form 14 title match outside a container-owned file or with a common-word token, a Form 15
  possessive where `<old>` is a common noun. Span-precedence attributes the occurrence to that
  form; it does not override the form's demotion (`patterns.md` "Phase 0"). A Form 14
  manifest/catalog `name` declaration is not demoted here: the scope rule and the common-word
  rule both exempt it, because the key is the registration rather than evidence of one.
  **Form 13 is deliberately absent:** its demoted alternative lands in Bucket 2, not here
- Form 2: bare token (`\b<old>\b`) when `<old>` is in the English-verb blocklist, and, under
  container-rename mode, the bare-token residue is excluded from Certain entirely rather than
  bucketed here per match (`patterns.md` "Phase 0b")
- Form 4/5/6/9 (chain forms) when no neighbor is a known skill name (failed promotion check above)
- Form 7: frontmatter chain string when token appears alone in description without other workflow tokens

**English-verb blocklist** (force ambiguous regardless of pattern position):

```text
confirm, test, review, fix, clean, build, lint, verify, plan, explore,
research, implement, retro, render, view, list, run, sort, filter, group,
merge, split, drop, pop, push, get, set, post, delete, put, head, body,
link, work, stop, start, pause, resume, log, watch, monitor, check,
validate, audit, compare, debug, trace, profile, scan, search, find,
load, save, copy, move, write, read, parse, render, print, format,
```

(Extend as new collisions surface.)

**Verb-sense collision the blocklist cannot serve.** The blocklist lists tokens that are English
verbs *in general*. It cannot cover a token that is a verb **in the consuming codebase**, a coined
or hyphenated term the project uses verbally hundreds of times. Both branches fail for such a
token:

- **Absent from the blocklist** → every bare-token hit is rated Certain, so the sweep proposes
  rewriting the verb uses.
- **Added to the blocklist** → every hit lands ambiguous, and the per-match rule below turns a
  handful of real defects into hundreds of confirmation prompts.

Extending the blocklist is therefore the wrong remedy; it swaps one unusable bucket for another.
The remedy is position: `patterns.md` Forms 13–15 anchor on syntax that only the container sense
can occupy (argument-to-a-management-command, a heading that is the token, the possessive clitic),
so they stay Certain regardless of blocklist membership. Reach for a position-anchored form before
reaching for the blocklist.

**Position-anchoring alone does not finish the job.** Forms 13–15 resolve only the lines they
match; the remaining bare-token lines still reach Form 2 and take its Certain default. What
removes them is `patterns.md` "Phase 0b: container-rename mode": when the renamed thing is a
container, bare-token position carries no signal, so the residue is excluded from Certain and
reported as an aggregate rather than as prompts. That mode rule is an allowlist over forms, not a
Form 2 filter: Forms 1, 3 and 13–15 are the whole Certain-eligible set, so Forms 8 and 12 lose
their Certain default there too and land in the Ambiguous bucket. Mode is decided by what is being
renamed, so it works where the blocklist cannot: it does not depend on anyone having listed the
token in advance.

**User flow:** present each match individually via `AskUserQuestion` with 3 lines of surrounding context. Three options per match: "rename this", "skip this", "skip remaining ambiguous". Always one-by-one, because batched confirmation defeats the safety purpose.

**Why per-match:** renaming the `confirm` skill does not mean every English use of "confirm" should change. When the renamed token is also a common verb, most bare-token hits are ordinary prose (research vocabulary, user-confirmation prompts, domain logic) and must be preserved; per-match confirmation lets the user catch each.

## Special case: Rename-documenting plan docs

Auto-exclude any match in the active plan/work-notes documents that document this rename (a plan file, migration notes, a changelog entry drafted for the rename) from all buckets. Both old and new names appear there by design in scope tables, success criteria, and decision logs.

Identify these documents from conversation context and the consuming repository's work-notes conventions (its CLAUDE.md / rules). When in doubt, exclude the file that documents the rename and report it in the Excluded row so the user can widen scope deliberately.

## Special case: Frozen historical records

Auto-exclude archived/completed work notes and frozen records of past work (finished plan documents, past changelog entries, retired design notes). If the consuming repository marks work-notes status in frontmatter or by directory convention, use that signal; otherwise treat clearly-archived paths as frozen. A released, dated or versioned entry in a live changelog is frozen too; only an entry drafted for this rename is not.

Without `--include-historical`, a frozen hit never enters a bucket and is never a question or a suggestion: the report counts it in the Excluded row and names it on one "Kept as history: `<file>:<line>`" line, with no advice to edit it. With `--include-historical`, frozen records are swept and triaged like any other file.

## Special case: Glossary-driven renames

When the pair comes from a domain glossary change ([SKILL.md](../SKILL.md#glossary-driven-renames)),
three classifications override every bucket above, Certain included, and are decided before it:

- **Stored value.** The hit sits in a value that outlives the code: a quoted literal assigned to,
  compared with or listed as a persisted field, enum member value or status string; a database
  migration, seed or fixture file; a message, event or API schema (`*.proto`, `*.avsc`, OpenAPI,
  JSON Schema). Never edited; named as a decision, a phased migration or a mapping, recorded as an
  ADR.
- **User-facing copy.** The hit sits in text a user reads: a string passed to a UI, an email or
  notification template, a localization file, or an error or validation message. Report-only; never
  edited. A hit matching the glossary entry's `Shown to users as:` wording is intended and left out.
- **ADR file name.** The hit is in an ADR's file name or number, or in a path or link naming that
  file. Kept; never edited. The ADR's text stays in the buckets and is updated.

When a hit's context does not show which it is, it goes to Ambiguous with its context, never to
Certain. Each list is counted in its own layer row of the report and recorded as spans, each with
its matched snippet, `(file, line, start, end)` for apply.md Phase 6.

A hit only the identifier-part pass finds (`learner` inside `addLearner`) is never Certain: a
declaration or call site goes to the refactor-tool list, any other to Ambiguous.

When the pair is a verb from an entity's `Actions:` line, a hit is in scope only where the verb names
that operation on that entity: beside the entity's name, or inside an identifier with it (`sendRefund`
for `Refund ... Actions: issue (Avoid: send)`). The verb used on anything else is ordinary English
and goes to Excluded; a hit whose context does not show the entity goes to Ambiguous.

## Special case: Memory entries

Claude Code auto-memory entries (the directory [SKILL.md "Auto-memory location"](../SKILL.md#auto-memory-location) resolves) and `MEMORY.md` indices describe past renames as append-only historical record.

Auto-exclude all memory paths from sweeps. If user explicitly wants to rename within memory (rare), they must opt in: `/docs-hygiene:rename-references <old> to <new> --include-memory`.

## Reporting bucket counts

After triage, present a summary before any Edit calls:

```text
Rename: <old> → <new>
Sweep results across <N> tracked files:

| Bucket          | Count | Default action       |
|-----------------|-------|----------------------|
| Certain         | <X>   | Auto-apply           |
| Chain-context   | <Y>   | Review-recommended   |
| Ambiguous       | <Z>   | Per-match confirm    |
| Excluded        | <W>   | Skipped (plan-docs/historical/memory/off-entity verb) |

Kept as history: <file>:<line>[, <file>:<line>...]  (frozen records; omit the line when none)

Certain examples: <1-2 matches as file:line: text>
Certain matches apply without a question. To review them one by one
instead, answer "review Certain one-by-one".

Proceed?
```

Print the two Certain lines only when the Certain count is above 0.

For a glossary-driven rename, add the layer rows after the bucket table:

```text
Layers:
- Code and identifiers: <n> (in the buckets; renamed in this reviewed change)
- Docs and ADR text: <n> (in the buckets; ADR file names kept: <k>)
- User-facing copy and error messages: <n> (report only)
- Stored values and migrations: <n> (never edited; decision: phased migration or mapping, recorded as an ADR)
```

Use `AskUserQuestion` to gate the proceed/abort decision.
