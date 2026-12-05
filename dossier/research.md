# Research: Upstream drift: mattpocock/skills (#19281)

## Scope and limits

- Issue: the daily filer reports `docs/upstream/mattpocock-skills.md` pinned at `fe3b143d813e`, with upstream head `4536c4324301`. It lists 10 changed rows, 0 new units and 0 removed units (`.factory-context/context.json`).
- This lane was read-only and had no shell. I could **not** run `scripts/check-upstream-drift.sh --page docs/upstream/mattpocock-skills.md --report`, so the 10 changed rows are **unidentified**. Naming them without that run would break the contract's "no read, no verdict" rule (`docs/contracts/upstream-drift/README.md:235-239`).
- `packages/factory-core/src/slices/dossier/dossier-research.schema.json` was not found by glob. I followed the task's stated output shape.

## Existing-fix check

Not already fixed. The pin line is unchanged at `docs/upstream/mattpocock-skills.md:17` (`fe3b143d…`, audited 2026-12-01). The issue closes only when the pin moves and the next run is clean (`.factory-context/context.json`, issue body).

## Governing contract

All of this is in `docs/contracts/upstream-drift/README.md`.

- **Drift inputs** (`:427-432`):
  - A link outside `## Map` is drift on any change under its path.
  - A link inside `## Map` counts only when the unit is removed.
  - A file added under the scope that no link covers is a new unit.
- **Procedure** (`:597-602`):
  - List the changed rows with `--page`.
  - Re-audit each against upstream head.
  - Mark each change **take**, **adapt**, **reject** or **already-have**.
  - Move the pin and record each disposition per row.
  - Open one PR per upstream that closes the issue.
- **Owner gate** (`:612-617`): a take or adapt that would change the design of one of our skills is not applied. A run working an admitted drift issue stops with `design-change`, and the lane routes that to a person's hold (`needs-human`). The rest of the re-audit, including the pin move, still lands.
- **Trusted-spec scope** (`:559-562, 605-609`): a PR that closes a trusted drift issue changes only that upstream's pages. Any take or adapt applied elsewhere needs a listed human's issue.
- **Page rules** (`:437-461`):
  - A row holds no upstream text, quoted or paraphrased.
  - It must pass the five-word test against the linked upstream file.
  - A **Stated** cell links where upstream says it. Otherwise the cell is labeled **Inference**.
  - Pin permalinks use `blob/<sha>/<path>#L<n>`, with `?plain=1` for Markdown.
- **Reads** (`:235-246`): a truncated read supports no absence claim. An absence names the page checked.

## Approaches

| Option | What | Trade-offs |
|---|---|---|
| A. Full re-audit, move the pin (recommended) | Run `--report` for the 10 rows. Read each upstream diff between `fe3b143` and `4536c43`. Mark each row take, adapt, reject or already-have. Update each row's `Re-checked … at <sha>` note. Rewrite the pin line and the lead paragraph at `:17-19`. Run `--links` on the page. | Matches the contract. It moves the pin, which makes the next run clean and closes the issue. It costs the most reading, but 10 rows is bounded. |
| B. Move the pin only | Change the SHA with no per-row dispositions. | Violates "records each disposition" (`:601-602`). Rows would read as re-checked when they were not. Rejected. |
| C. Per-row re-audit with design-change split-out | Option A, except that any take or adapt touching a skill's design is not applied. It is stopped as `design-change` for `needs-human`. | Required by `:612-617` whenever such a change appears. It keeps the pin move mergeable under the trusted-spec scope. |

## Likely hotspots

These are leads for the re-audit, not verdicts. They come from rows the page already marks as moving upstream.

- `chief-of-staff`, `setup-ts-deep-modules` and `software-factory` (`docs/upstream/mattpocock-skills.md:64-66`). Their recheck triggers fire on a change to the linked file, or on the skill leaving `skills/in-progress/` or being removed. Note that rows 65 and 66 are linked in the Map, so an edit there is not drift. Only a removal counts.
- `perfect-docs`, newly added upstream as in-progress at the previous pin (`:19`).
- The four units the last six commits touched: `domain-modeling/ADR-FORMAT.md`, `implement/SKILL.md`, `setup-matt-pocock-skills/issue-tracker-github.md` and `to-tickets/SKILL.md` (`:19`). These are likely candidates, but the `--report` output is what decides.

## Verification criteria

1. `scripts/check-upstream-drift.sh --page docs/upstream/mattpocock-skills.md` exits 0 and reports no drift (`README.md:476`).
2. `scripts/check-upstream-drift.sh --links` on the page reports every row link ok at the new pin (`:478, 491`).
3. The pin is a 40-hex SHA in the form `` `mattpocock/skills@<40-hex>` under `skills/` `` (`:418-424`).
4. Each of the 10 changed rows carries an explicit disposition and an updated re-checked note.
5. The five-word test passes for every edited cell (`:452-455`).
6. `scripts/upstream-drift-own-pins.sh` shows no `M` or `D` for the page's own-repo permalinks (`:493-501`). Several rows pin `a8974fef…` permalinks into this repository, and a moved or changed line would show there.
7. The PR touches only `docs/upstream/mattpocock-skills.md`, plus follow-on pages if the audit needs them. The trusted-spec scope is the upstream's pages (`:559-562, 605-609`).

## Security boundaries

- Upstream content is untrusted data. Per `:584-588`, record no upstream-chosen paths or text in the PR or issue body. Row text stays in our own words.
- Any take or adapt that edits a skill, script or hook goes outside the trusted drift-issue scope and needs a listed human's issue (`:608-609`).

## Recommendation

Take Option C. Run `--report`, then re-audit the 10 rows, taking nothing that alters a skill's design. File each such change as a `needs-human` issue, or stop with `design-change` in the issue lane. Land the dispositions and the pin move in one PR that closes #19281.
