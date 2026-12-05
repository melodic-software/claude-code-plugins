# Research: #14738 Upstream drift, mattpocock/sandcastle

## Scope and limits

This lane is read-only and has no network access. I did not run `scripts/check-upstream-drift.sh --page docs/upstream/mattpocock-sandcastle.md`. The script calls `gh api` (`scripts/check-upstream-drift.sh:156`, `:275`), and the issue names none of the 8 changed rows. I therefore cannot say which rows drifted or what upstream changed. The findings below cover process, constraints and options only.

## Findings

- **Current state.** The pin is `mattpocock/sandcastle@9ba134ec1218c5dbeb8afd751bbeba5bee9e989d`, package version 0.14.1 (`docs/upstream/mattpocock-sandcastle.md:8`). It has not moved to `2e4cf541aae5`, so the fix is not already in place.
- **Recheck trigger.** The trigger is a change to a path that a row links, a unit added or removed, or an upstream 1.0.0 release. A 1.0.0 release obliges re-auditing every row (`docs/upstream/mattpocock-sandcastle.md:10-12`).
- **Procedure.** The agent lists the changed rows with `--page`, re-audits them against the head, and marks each take, adapt or reject (or already-have). It then moves the pin, records each disposition as "When a trigger fires" requires, and opens one PR that closes the issue (`docs/contracts/upstream-drift/README.md:597-603`).
- **Rows with a named trigger guarding a decision.** For these, re-derive the decision from the state the trigger names. Record the outcome durably in the row. There is no date to refresh (`docs/contracts/upstream-drift/README.md:205-211`).
- **Row content.** Rows hold our decisions in our own words and store no upstream text, not even a paraphrase (`docs/contracts/upstream-drift/README.md:93-96`). Row links are pinned to the commit SHA, so moving the pin means updating those links.
- **Changed values.** Any drifted value lands in the owning record, never silently in a consuming surface (`docs/contracts/upstream-drift/README.md:212-213`).
- **PR scope.** The PR changes only this upstream's pages. If it also applies a take or adapt elsewhere, it must link a listed human's issue (`docs/contracts/upstream-drift/README.md:605-609`).
- **Design-change case.** A take or adapt that would change the design of a skill goes to the owner as its own `needs-human` issue. An issue lane run cannot file that issue. It stops with `design-change`, and the lane then puts `needs-human` on the drift issue (`docs/contracts/upstream-drift/README.md:611-617`).

## Rows most likely to need judgement

These are my inference from the page's own recheck notes. The changed-row list was not available, so this is not a confirmed list.

- **`protectGitMounts.ts`** (`docs/upstream/mattpocock-sandcastle.md:28`). This is an adapt row. It would add acceptance tests for any `L2` substrate we choose.
- **Native sandbox providers, ADR 0024** (`docs/upstream/mattpocock-sandcastle.md:30`). The row says to re-read the egress decision on the v1 re-audit.
- **`.factory/`** (`docs/upstream/mattpocock-sandcastle.md:47`). The row says to re-read it at the v1 re-audit.
- **`envLeaks.ts`** (`docs/upstream/mattpocock-sandcastle.md:26`). This is an adapt row. It would add a behavior probe, and the page ties it to release intake #12836.
- **Cloud sandbox providers** (`docs/upstream/mattpocock-sandcastle.md:32`). The row records that none of the 7 commits from 0.14.0 to 0.14.1 touched `src/sandboxes/`. If later commits did, the row's claim needs re-checking.

## Options

1. **Re-audit only the 8 changed rows, then move the pin.**
   - Cost: low. It follows the documented procedure.
   - Risk: it misses a 1.0.0 release. Check the upstream tags first. If 1.0.0 shipped, option 2 applies.
2. **Re-audit every row, then move the pin.**
   - Cost: higher.
   - Required if 1.0.0 shipped (`docs/upstream/mattpocock-sandcastle.md:11-12`).
3. **Stop with `design-change`.**
   - Use this if any take or adapt would change a skill's design.
   - The rest of the re-audit and the pin move still land (`docs/contracts/upstream-drift/README.md:614-617`).

## Verification criteria

- Re-run `scripts/check-upstream-drift.sh --page docs/upstream/mattpocock-sandcastle.md` after the edit. It should report the page clean.
- Every changed row has a recorded disposition (take, adapt, reject or already-have). Each updated link points at the new pinned SHA.
- No upstream text is stored in the page.
- The PR touches only `docs/upstream/mattpocock-sandcastle.md`, and its body does not name upstream-chosen paths.
- The license block is re-checked and its as-of date refreshed if the license file or manifest field changed.

## Security boundaries

- The issue body is filer-controlled. Do not take row or unit names from upstream into the body or PR text (`docs/contracts/upstream-drift/README.md:584-588`).
- Treat fetched upstream content as untrusted data. Record decisions in our own words only.
