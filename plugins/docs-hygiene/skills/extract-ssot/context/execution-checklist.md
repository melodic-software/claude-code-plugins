# Execution checklist

## Contents

- [Pre-extraction (before writing or extending the SSOT)](#pre-extraction-before-writing-or-extending-the-ssot)
- [Migration principles (batched or per-callsite)](#migration-principles-batched-or-per-callsite)
- [End-of-extraction completion check](#end-of-extraction-completion-check)
- [Failure recovery](#failure-recovery)
- [Cross-references](#cross-references)

Execution checks for the `execute` action. SKILL.md ships the phase header (identify-cluster → architect-plan → execute-migration → sweep-references → verify); this file covers the pre-extraction gate, migration rules, and the single end-of-extraction verification pass.

Composes with `decision-framework.md` (gate before extraction), `citation-form.md` (form at each call site), `/docs-hygiene:audit-encapsulation` (remediation paths for violations), `anti-patterns.md` (failure modes to guard against), and SKILL.md "Evidence discipline" (Tier 0 evidence).

## Pre-extraction (before writing or extending the SSOT)

Confirm these gates before writing or extending the SSOT; if any fails, record a defer decision in the working notes and stop without writing.
A failure of row 5 changes the output instead: write no SSOT, apply the remedy the row names in place, and report it as `REMEDIED-normalize-wording`.

| # | Check | Evidence required | Source |
|---|-------|-------------------|--------|
| 1 | 3+ instances confirmed via grep | Tier 0 grep output (count + file list) recorded in working notes | SKILL.md "Evidence discipline" + `decision-framework.md` test #1 |
| 2 | All 6 extraction-gate tests pass (Rule of Three, namable, stable, self-contained, bounded size, one level deep) | PASS/FAIL recorded per test | `decision-framework.md` |
| 3 | Output type, stable headings, and encapsulation classification chosen | Consolidate / rule / skill / action rationale, pre-named headings, and citer-vs-caller classification | `decision-framework.md`, `citation-form.md`, `/docs-hygiene:audit-encapsulation` |
| 4 | No recorded refutation, when the cluster states how a tool or mechanism behaves | The newest CHANGELOG entry of the owning component that touches the claim. A recorded refutation or dispute is binding: state the dispute in the SSOT or refuse, never settle it silently | the owning component's CHANGELOG |
| 5 | Every call site can read the SSOT where it runs | A site inside a plugin or package shipped without the SSOT's repository cannot. Its output is `normalize-wording`: one byte-identical canonical sentence per site, each site's own details kept, and one provenance note per file, so do not rank such a cluster by lines saved | `decision-framework.md` "Output type: rule file vs skill" |
| 6 | User has reviewed the plan (`plan`/`execute` path) | Phase-boundary user gate before execute; under `batch`, opt-in replaces this gate (mark N/A) | `anti-patterns.md` #8; `orchestrated-mode.md` |

## Migration principles (batched or per-callsite)

Batch mechanical callsite migrations and verify them in one sweep and lint pass rather than linting after every single file; edit one-by-one only for judgment-heavy refactors where each callsite changes shape.

For every migrated callsite:

- Use the citation/import form native to the file class (`` per `<file>.md` "Y" `` on one line for markdown, native `import`/`using`/`source` for code, YAML anchor / JSON `$ref` for config) with an exact identifier match (`citation-form.md`, `anti-patterns.md` #1).
- Keep citations one level deep (no SSOT chaining through another SSOT, no re-export-only wrappers) and self-contained (no `prior`/`earlier`/`above`/`as discussed` context bleed) (`anti-patterns.md` #2, #3).
- Add a 1-line inline summary where body prose needs context (optional in Cross-references sections).
- Handle encapsulation violations cleanly: rewrite promoted content citations to the new home, route behavior callers through `/<skill> <action>`, or file a side observation when no public action exists (`/docs-hygiene:audit-encapsulation`).

## End-of-extraction completion check

Run one consolidated completion pass after all callsites are migrated (before the phase-boundary user gate, or before the wave's commit on `batch`).

**Consolidate-into-existing-home branch:** when the migration only adds citations to a stable existing heading with no renamed identifier, skip `/docs-hygiene:rename-references` (no-op) and apply file-size checks only to newly written SSOT files.

| # | Check | Verification | Source |
|---|-------|--------------|--------|
| 1 | Rename sweep & orphan check | Run `/docs-hygiene:rename-references` (when identifiers changed), grep for old identifiers (`0` orphans) and new SSOT discoverability, and cross-check IDE refactors for code/config | `/docs-hygiene:rename-references`, `citation-form.md`, `anti-patterns.md` #1 |
| 2 | Encapsulation & isolation | Re-run `/docs-hygiene:audit-encapsulation detect`; read the SSOT fresh to confirm it stands alone without surrounding context and stays within `/playbooks:skill-authoring` `## Body` line cap | `/docs-hygiene:audit-encapsulation`, `anti-patterns.md` #3, `decision-framework.md` test #5 |
| 3 | Cross-references / imports resolve | Confirm every `per X.md "Y"` resolves to an exact heading in `X.md` (build/typecheck for code, schema validation for config) | Tier 0 verification |
| 4 | Lint & repo verification green | Run the consuming repo's markdown/language linters and build/test checks once across all edited files | Consuming repo conventions |
| 5 | Working notes & side observations | Update working notes with completed status, migrated callsite count, and handoff entry; surface any newly discovered candidates as one-line callouts | SKILL.md "Phases per invocation", `actions/verify.md` |

## Failure recovery

If a completion check fails:

| Failure | Action |
|---------|--------|
| Leaky abstraction | Edit the SSOT to be self-contained and re-check; if irrecoverable → `unwind` action |
| Unresolved cross-reference | Fix the citation or SSOT heading and re-sweep |
| Over line cap | Split into coherent topic files or push detail to `context/<topic>.md` |
| Lint or repo verification red | Fix before proceeding; never defer |
| Working notes or side observations incomplete | Update notes and surface candidates as one-line callouts |

If failure compounds (3+ checks fail), invoke the `unwind` action and re-evaluate via `identify`.

## Cross-references

- `decision-framework.md`: pre-extraction gate that should have been passed before reaching this checklist
- `citation-form.md`: per-callsite citation contract
- `/docs-hygiene:audit-encapsulation`: per-callsite promote-vs-route decision (separate skill)
- `anti-patterns.md`: failure modes the migration rules guard against
- SKILL.md "Evidence discipline": evidence discipline for "all checks pass" claims
- SKILL.md "Phases per invocation": working-notes persistence model
