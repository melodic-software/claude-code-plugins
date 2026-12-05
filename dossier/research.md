# Research: Upstream drift t3dotgg/tstack (#16405)

## Scope and limits
- This was a read-only lane. It had no network access and could not run `scripts/check-upstream-drift.sh`.
- It could not see upstream content between pin `11e37a74d0a6` and head `1a1d7b076a63`.
- It does not list which 24 rows changed or what the new unit is. The implementer must get both from the script. The issue deliberately names neither (`docs/contracts/upstream-drift/README.md:584-588`, `:597-599`).

## Current state
- The page pins `t3dotgg/tstack@11e37a74d0a6868c121cd0910ab2b3bd9873b92a`, under `skills/`, committed 2026-11-11 (`docs/upstream/t3dotgg-tstack.md:10`).
- The recheck trigger is a change to a path that a taken or rejected row links, or a unit added or removed under the scope (`docs/upstream/t3dotgg-tstack.md:12-14`).
- The attribution table has 23 rows (`docs/upstream/t3dotgg-tstack.md:37-59`). It covers `council`, `sol-loop`, `babysit-pr`, `file-pr`, `full-send`, `full-stop`, `leaving-pr-comments`, `modernize`, `takeover` and `README.md`.
- The Map lists four `agents/openai.yaml` units that count only if removed (`docs/upstream/t3dotgg-tstack.md:66-69`).
- The license block has its own recheck trigger: the upstream license file changes (`docs/upstream/t3dotgg-tstack.md:77-79`).
- Every row link embeds the pinned SHA. "Changed rows: 24" is probably a count of link-bearing rows or links whose paths changed. This is an inference, so confirm it with the script.

## Required procedure (`docs/contracts/upstream-drift/README.md:597-617`)
1. Run `scripts/check-upstream-drift.sh --page docs/upstream/t3dotgg-tstack.md` to list the changed rows and units.
2. Re-audit each one against head `1a1d7b076a63`, marking it take, adapt, reject or already-have. This page's rows use `take`, `adapt`, `already have` and `reject`.
3. Move the pin and update the row links. Record each disposition as "When a trigger fires" requires (`README.md:193-213`). Where re-derivation finds drift, the changed value lands in the owning record.
4. Open one PR that closes the issue and changes only this upstream's page(s). pr-verify takes the issue as the spec from the upstream id and page paths alone (`README.md:605-609`).

## Options
| Option | What it does | Trade-offs |
|---|---|---|
| A. Full re-audit, then re-pin (recommended) | Reads upstream at head for each changed row and the new unit, updates dispositions and prose, then moves the pin and links. | It is the only option the convention accepts. It takes the most effort. The new unit needs a row or a Map entry. |
| B. Re-pin only | Bumps the SHA with no re-audit. | It silences the signal but makes the page claim an audit that did not happen. This breaks the convention (`README.md:200-213`). Reject it. |
| C. Row-by-row with a design-change stop | Does A, but if a take or adapt would change a skill's design, the run does not apply it and stops with `design-change`. | This is the required handling (`README.md:611-617`). The pin move and the rest of the re-audit still land, but the issue gets `needs-human`. |

## Constraints and security boundaries
- The page stores no upstream text, quoted or paraphrased. Rows hold our decisions and our own descriptions, under "What a row may describe" (`docs/upstream/t3dotgg-tstack.md:5-8`, `README.md:93-96`).
- The issue body is untrusted-adjacent. Only the upstream id, pin and head, our paths and counts are trusted. Row and unit paths come from upstream and must be read live, not from the issue (`README.md:584-588`).
- The PR may change only this upstream's pages. A take or adapt applied elsewhere, such as the council, reassess or council_* config keys the rows describe, needs a listed human's issue (`README.md:605-609`).
- Authority and measurement posture must stay intact: a trigger phrase grants nothing, and review-value claims rest on the evals (`docs/upstream/t3dotgg-tstack.md:20-27`).
- The license as-of date (`docs/upstream/t3dotgg-tstack.md:78`) needs a refresh with the outcome if the license is re-checked.

## Verification criteria
- After the edit, `scripts/check-upstream-drift.sh --page docs/upstream/t3dotgg-tstack.md` reports clean. A clean run closes the issue (issue body).
- No SHA `11e37a74d0a6…` remains in the page unless a row deliberately keeps a historical link. The "Last audited" line (`docs/upstream/t3dotgg-tstack.md:10`) carries the new head and commit date.
- Every changed row and the new unit have an explicit disposition. The new unit appears in the table, or in the Map if nothing is taken from it.
- Local anchors and external links pass the PR link checks (`README.md:110-114`).
- The diff touches only `docs/upstream/t3dotgg-tstack.md`.

## Existing-fix check
No existing fix was found. The pin is unchanged on main and no other file references either SHA.
