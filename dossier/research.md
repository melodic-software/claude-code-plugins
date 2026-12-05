# Research: Upstream drift: cursor/plugins (#16404)

## Scope
Page `docs/upstream/cursor-pstack.md` is pinned at `41e400932eca` (marker line `docs/upstream/cursor-pstack.md:10`). Upstream head is `a19705b938ad`. The issue reports 96 changed rows, 1 new unit and 0 removed units.

## Existing-fix check
Not fixed. The pin at `docs/upstream/cursor-pstack.md:10` is unchanged, so `existing_fix_detected` is false.

## Limits of this run
- The run was read-only and offline-safe, so I did not run `scripts/check-upstream-drift.sh`. I could not list the changed rows or the new unit. The issue body names none of them, and by design the filer never writes upstream paths (`docs/contracts/upstream-drift/README.md:584-588`).
- The schema file `packages/factory-core/src/slices/dossier/dossier-research.schema.json` is not in the checkout, so I could not check my output against it.

## Governing contract (`docs/contracts/upstream-drift/README.md`)
- **Procedure.** The agent runs `scripts/check-upstream-drift.sh --page docs/upstream/cursor-pstack.md` to list the changed rows and units. It re-audits each against the upstream head. It marks each **take**, **adapt** or **reject**, or **already-have** on a page whose rows use it. It moves the pin, records each disposition, and opens one PR per upstream that closes the issue (lines 597-609).
- **Pin form.** The marker needs a full 40-hex SHA. A re-pin must keep the `under pstack/` scope. Run `--links` after re-pinning, because every row link must carry the new pin and resolve (lines 418-435, 491).
- **What a row may hold.** It holds no upstream text, quoted or paraphrased, and it must pass the five-word test. A **Stated** cell links the file and line at the pin; without one the label is **Inference** (lines 446-458).
- **Deleted upstream paths.** The page already names these in code font with no link, because a link must resolve at the pin (`docs/upstream/cursor-pstack.md:42`).
- **Design changes.** A take or adapt that would change the design of one of our skills is not applied. It goes in its own `needs-human` issue, which the PR body lists. The rest of the re-audit still lands. An issue lane run cannot file that issue, so it stops with `design-change` instead (lines 612-617).
- **Narrative convention.** The page's prose records each interval ("Between X and Y ... touched `pstack/`") and each row's "Re-checked at <sha>" outcome (`docs/upstream/cursor-pstack.md:12-47`). The new audit should add a paragraph for `41e400932e` → `a19705b938`. Rows marked "Decided 2026-11-12" keep their decisions unless the change touches them.
- **Own-repo permalinks.** Permalinks into this repo are checked by `scripts/upstream-drift-own-pins.sh` (lines 493-501). They are pinned to commit a8974fef…, and a re-audit moves them.

## Options
1. **One re-audit PR (recommended).** Run `--report`, triage the 96 rows by skill, and update each affected row's "Re-checked at" clause and disposition. Move the pin, run `--links`, and run the drift check to confirm it is clean. Trade-off: it is a large single PR. It matches the contract's one-PR-per-upstream rule, and the pr-verify trusted spec only covers a PR that changes that upstream's pages alone (lines 605-609).
2. **Split into several PRs by skill.** This is a smaller review each, but the contract says one PR per upstream. The pin can only move once, so partial PRs leave the issue open and risk a mixed state. Not recommended.
3. **Re-pin without row analysis.** The contract forbids this. A pin move is valid only after each changed row is re-audited (lines 195-213, 597-603).

## Risks and security boundaries
- Upstream-chosen file paths and text are untrusted. Do not copy upstream wording into rows (five-word test).
- A take or adapt that changes one of our skills' design must be escalated, not applied.
- Edits are limited to `docs/upstream/cursor-pstack.md`, plus any changelog the repo requires. The trusted spec forbids touching other pages.
- If a row's upstream path was deleted, remove its link.
- Keep the Conflict column checked against the Pocock-derived skills listed in `mattpocock-skills.md`.

## Verification criteria
- `scripts/check-upstream-drift.sh --page docs/upstream/cursor-pstack.md` exits 0 and prints no drift.
- `--links` reports every row link ok at the new 40-hex pin.
- The `Last audited upstream state` marker holds the full new head SHA (`a19705b938ad…`, expanded to 40 hex) under `pstack/`, and the pstack version in the parenthesis is updated.
- Every changed row and the new unit have a recorded disposition. Any design change has its own `needs-human` issue.
- The next daily run is clean, which closes #16404.
