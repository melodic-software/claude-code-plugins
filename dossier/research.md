# Research dossier: blocked, no issue input

## Status

Research could not be performed. The run is unattended, so nobody could supply the missing input.

## What was checked (read-only)

- The prompt names an issue specification as an input, but none was included. There is no issue number, title or body.
- `packages/factory-core/src/slices/dossier/*` matched no files, so the output schema cited in the task is not in this checkout.
- `dossier/*` matched no files, so no dossier directory or prior explore output exists.
- `.factory.json` enables the dossier stage with the `explore`, `research` and `prototype` activities. The `factory-dossier` lane allows the `read`, `mutate-issue` and `mutate-branch` effects (`.factory.json:115-122`). The dossier branch prefix is `dossier/issue-` (`.factory.json:174-177`).
- `AGENTS.md` sets agent safety rules, including no commenting outside the allowed orgs and no bypass-permission modes (`AGENTS.md:18`, `AGENTS.md:28`).

## Findings

No grounded options, trade-offs, or standards constraints can be given without the issue. Any recommendation written now would be a guess, which rule 2 forbids.

## Existing-fix check

Not performed, because there is no issue to compare against the default branch. `existing_fix_detected` is false by default, not because the issue was confirmed unresolved.

## Needed from a human

1. Re-dispatch this lane with the issue number or body.
2. Confirm where the dossier research schema lives. It may be in another repository or on another branch.
3. If the dispatch was a mistake, apply the repository's human-gated label to the issue or PR. This run could not apply it, because it has no issue reference and no write tools.

## Left undone

All research, option comparison, verification criteria and the existing-fix check.
