# Research: #16405 Upstream drift: t3dotgg/tstack

## Scope and grounding
- The issue is the filer's drift report. The page is `docs/upstream/t3dotgg-tstack.md`, with pin `11e37a74d0a6` and upstream head `1a1d7b076a63`. It reports 24 changed rows, 1 new unit and 0 removed units (`.factory-context/context.json`, `body`).
- The page's pin marker is at `docs/upstream/t3dotgg-tstack.md:10`. Its recheck trigger is at `:12-14`. Its attribution table has 23 rows, `:37-59`. Its `## Map` section lists 4 `agents/openai.yaml` units at `:66-69`.
- This lane was read-only and ran no commands, so it did not run the drift script. The changed row list and the new unit's path are therefore unknown (see open questions).
- The schema `packages/factory-core/src/slices/dossier/dossier-research.schema.json` is not in the checkout (Glob found nothing).

## Existing-fix check
- Not already fixed. The pin at `docs/upstream/t3dotgg-tstack.md:10` is still the old commit.
- `docs/contracts/upstream-drift/README.md:597-603` says moving the pin makes the next run clean, and that is what closes the issue.

## Contract constraints (`docs/contracts/upstream-drift/README.md`)
- **Listing:** run `scripts/check-upstream-drift.sh --page <page>` (`:597-599`). Use `--report` for machine-readable rows (`:477`).
- **Dispositions:** mark each change take, adapt, reject or already-have, move the pin, and open one pull request per upstream (`:599-603`).
- **Drift inputs** (`:427-429`):
  - A change under a linked path outside `## Map` is drift.
  - A `## Map` link counts only if the unit is removed.
  - A new file under `skills/` that no link covers is a new unit and needs a row.
- **Row text** (`:446-461`):
  - Rows are written from the mechanism, in our own words.
  - The five-word test: no run of five or more words may match upstream text, other than a name.
  - A **Stated** label must link to the file and line at the new pin. Otherwise the label is **Inference**.
- **Re-pin links** (`:441`, `:491`): every row link carries the page's own pin. Run `--links` after re-pinning.
- **Design changes** (`:611-617`): a take or adapt that would change the design of one of our skills is not applied. An issue-lane run stops with `design-change` naming it, and the lane puts `needs-human` on the issue.
- **Scope of the pull request** (`:605-609`): it may change only this upstream's page, so any applied take or adapt elsewhere needs a separate issue.
- **Recheck trigger** (`:433-435`): the trigger text is the same on every git-pinned page. The License notice stamp at `docs/upstream/t3dotgg-tstack.md:77-79` follows its own trigger, which is whether the upstream license file changed.

## Options

### A. Page-only re-audit (recommended)
- List the changed rows and the new unit with `scripts/check-upstream-drift.sh --page docs/upstream/t3dotgg-tstack.md --report`.
- Read each changed upstream file at head `1a1d7b076a63`. Use a complete read, not a summarizing fetch (`README.md:235-246`: a truncated read supports no absence claim).
- Re-judge each affected row against our current surfaces:
  - The review plugin's council skill and its config keys.
  - `plugins/source-control/reference/review-discipline.md`.
  - The `pull-request` and `babysit-prs` references.
  - The `work-items` never-merge boundary.
- Rewrite only the disposition cells that changed. Keep the old disposition where the change does not touch the decision.
- Add a row for the new unit, or list it under `## Map` if we take nothing from it.
- Update the pin to the 40-hex head and the `committed <date>` text. Update every row link to the new pin.
- Run `--links` and a plain drift check on the page.
- **Trade-offs:** this is the smallest change and sits inside the trusted-spec scope. It cannot apply a new take or adapt.
- **Security:** it adds no code or config, and the page holds no upstream text.

### B. Re-audit plus applying new takes or adapts
- Any applied change needs a human-authored issue, because the trusted drift spec limits the pull request to this upstream's pages (`README.md:605-609`).
- This is only appropriate if a changed row implies a design change. Then stop with `design-change` and hand it to the owner (`:611-617`).

### C. Move the pin without re-judging rows
- Rejected. The contract requires a disposition for each changed row (`README.md:597-603`). Moving the pin without one would silently hide drift.

## Risks
- **Own wording drift:** row text must not copy upstream phrasing. Run the five-word test on every rewritten cell.
- **Dead row anchors:** row links with `#L<n>` anchors, such as the `council` SKILL.md `#L61`, `#L28` and `#L30` links and the `sol-loop` `#L8` and `#L13` links, may point at different content at the new pin. Re-check each anchor's content and the **Stated** label, or relabel it **Inference**.
- **Stale cross-references:** rows cite local paths and config keys, such as `council_members`, `council_max_rounds`, `council_scores`, `fanout_diversity` and the `reassess` action. These may have changed since 2026-11-11, so verify them against the current tree.
- **Possible fork:** the page's own rows say what we do, and some of those decisions depend on eval results that are linked on the page. Do not alter the evals' linked claims.

## Verification criteria
- `scripts/check-upstream-drift.sh --page docs/upstream/t3dotgg-tstack.md` exits 0 (clean).
- `scripts/check-upstream-drift.sh --links` shows no `missing-at-pin`, `wrong-sha` or `bad-form` link.
- The page's own-repo permalink pins pass `scripts/upstream-drift-own-pins.sh`.
- Link checks and `scripts/check-line-citations.py` pass. Bare line numbers must not increase.
- The pull request touches only `docs/upstream/t3dotgg-tstack.md`, plus a fragment only if the contract requires one.

## Recommendation
- Take option A.
- Run the issue lane with network access to list the 24 rows and the new unit.
- Stop with `design-change` if any row would require changing a skill's design.
