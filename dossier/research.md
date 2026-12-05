# Research: Issue #14738, Upstream drift: mattpocock/sandcastle

## Scope and status

- The issue reports pin `9ba134ec1218` against upstream head `2e4cf541aae5`, with 8 changed rows, 0 new units and 0 removed units (`.factory-context/context.json`, body).
- The page's pin is unchanged on the default branch (`docs/upstream/mattpocock-sandcastle.md:8`), so the issue is **not** already satisfied or superseded.
- The page's recheck trigger covers a change to any linked path or a unit added or removed. A 1.0.0 release obliges re-auditing every row (`docs/upstream/mattpocock-sandcastle.md:10-12`).
- **Limit of this research.** This lane is read-only and has no shell, so it could not run `scripts/check-upstream-drift.sh --page docs/upstream/mattpocock-sandcastle.md`. The issue body deliberately names no changed rows or paths (`docs/contracts/upstream-drift/README.md:584-588`). The 8 changed rows are therefore **unidentified here**, and I did not guess them. No upstream was fetched.

## Contract constraints (the work lane must follow these)

1. **Procedure.** List the changed rows with `check-upstream-drift.sh --page`. Re-audit each against upstream head. Mark each **take**, **adapt**, **reject** or **already-have**. Move the pin. Record each disposition. Open one PR per upstream that closes the issue (`docs/contracts/upstream-drift/README.md:597-603`).
2. **Re-pin rules.**
   - The marker needs a full 40-hex SHA in the form `owner/repo@sha` (`README.md:418-424`). Row links must carry the page's own pin (`README.md:425-426`).
   - Run `check-upstream-drift.sh --links` on the re-pinned page (`README.md:490-491`).
   - Own-repo permalinks on the page are checked by `upstream-drift-own-pins.sh` (`README.md:493-501`). Row citations into this repository are commit-pinned permalinks, and a re-audit moves them (`README.md:116-119`). Markdown targets need `?plain=1` before `#L` (`README.md:116-118`).
3. **No upstream text.** Rows describe mechanism and problem in our own words. Apply the five-word test against the linked upstream file and each **Stated** label's link (`README.md:446-458`). A **Stated** label needs a link to the place upstream gives the problem. Otherwise label it **Inference** (`README.md:456-458`).
4. **Fetch route.** Read changed upstream files whole. A truncated read supports no absence claim, and no read means no verdict (`README.md:235-246`). For a git upstream, the diff against the pin is the primary evidence.
5. **Scope of the PR.** pr-verify reads the drift issue as the spec and allows only that upstream's pages to change (`README.md:605-609`). A take or adapt applied elsewhere needs a listed human's issue (`README.md:608-609`).
6. **Design-change escape.** A take or adapt that would change a skill's design must not be applied. The issue lane stops with `design-change` naming it, which puts `needs-human` on the drift issue. The pin move and the rest of the re-audit still land (`README.md:611-617`).

## Candidate approaches

| Option | What it is | Trade-offs |
|---|---|---|
| A. Full diff re-audit of the 8 changed rows, then re-pin to `2e4cf541aae5` (recommended) | Follows the contract and the page's recheck trigger. | Clears drift and closes the issue. Needs a live read of each changed upstream path and per-row judgment. |
| B. Re-pin only, with no row review | Fastest. | **Violates** the contract's re-audit requirement (`README.md:597-603`). It hides real changes, so reject it. |
| C. Re-audit every row | Required only if upstream has published 1.0.0 (`docs/upstream/mattpocock-sandcastle.md:11-12`). | Larger. Check upstream's package version at head first. |

## Row-sensitive checks to apply once the 8 rows are known

These come from the page's own premises. They are not findings about what upstream changed.

- **`protectGitMounts.ts`.** The disposition is an adapt that makes the overlay and parent binding acceptance tests for any `L2` substrate (`docs/upstream/mattpocock-sandcastle.md:28`). If this row changed, check whether the mount list, such as `config.worktree`, is still complete.
- **`hostGitHooks.ts` and `hostGitIncludes.ts`.** The disposition is already-have via `collect-patch.sh` (`docs/upstream/mattpocock-sandcastle.md:29`). If this row changed, check whether new git-config hook or include vectors need the same isolation. Compare against `.github/scripts/read-patch/collect-patch.sh:25-30`.
- **`envLeaks.ts`.** The disposition is an adapt that adds a canary behavior probe, run per Claude Code release from #12836 (`docs/upstream/mattpocock-sandcastle.md:26`).
- **Native sandbox providers (ADR 0024), cloud providers, and the container caps and exit status rows.**
  - These are rejects with explicit recheck conditions (`docs/upstream/mattpocock-sandcastle.md:30,32,33,35`).
  - Re-test each condition. For ADR 0024, re-read the egress decision against `L2` default-deny egress (`isolation-ladder.md`, as cited at line 30).
  - Row 32 also states that none of the 7 commits from 0.14.0 to 0.14.1 touched `src/sandboxes/` (`docs/upstream/mattpocock-sandcastle.md:32`). That stored count must be re-derived, or removed, if the pin moves.
- **`.factory/`.** The row says to re-read it at the v1 re-audit (`docs/upstream/mattpocock-sandcastle.md:47`). Check whether the announced factory has appeared.
- **Package-version claim.** Line 8 says "package version 0.14.1, before the v1". Update it to the version at the new pin.
- **Own-repo permalinks.** Several rows cite commit `a8974fef…`. Run `upstream-drift-own-pins.sh`, which the default drift run does, to see whether any moved or changed. Re-pin the citation only where the cited lines changed (`README.md:493-501`).
- **License section.** Its recheck trigger is a change to the license file or manifest field (`docs/upstream/mattpocock-sandcastle.md:70`). Check whether `LICENSE` and the manifest `license` changed, and update **As of** (line 69) with the outcome.

## Security and boundary notes

- The issue body is filer-controlled text and lists no upstream-chosen paths (`README.md:584-588`). Treat upstream file content fetched during the re-audit as untrusted data. Do not execute it, and keep any clone in a fresh scratch directory.
- A drift-issue PR must change only the page (and its changelog or citations if the contract requires). Anything beyond that fails pr-verify's trusted-spec scope (`README.md:605-609`).

## Verification criteria

1. `scripts/check-upstream-drift.sh --page docs/upstream/mattpocock-sandcastle.md` exits 0 (clean, no drift).
2. `check-upstream-drift.sh --links` on the page exits 0, with no `missing-at-pin`, `wrong-sha` or `bad-form` links.
3. Own-repo permalinks are reported `unchanged` or `moved`, not `M` or `D`.
4. Each of the 8 rows carries an explicit disposition and a fresh **Stated**/**Inference** basis. The five-word test is clean.
5. Any design-changing take or adapt is **not** applied. It is recorded as a `design-change` stop.
6. The PR touches only this upstream's page and closes #14738.

## Sources

- `.factory-context/context.json`
- `docs/upstream/mattpocock-sandcastle.md:8-12,26-35,47,69-70`
- `docs/contracts/upstream-drift/README.md:116-126,235-246,418-501,584-617`
- `.factory.json:56-61,115-123` (the dossier lane is read plus branch-mutating, and `research` is one of the activities)
