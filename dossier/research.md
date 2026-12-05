# Dossier research

## Status: blocked, human input needed

This research lane could not run because two inputs were missing.

1. **No issue specification.** The run supplied the lane instructions but no issue number, title or body. I can't ground research in a problem I can't see, and I won't invent one.
2. **The schema file is missing.** `packages/factory-core/src/slices/dossier/dossier-research.schema.json` isn't in this checkout. A glob for `packages/factory-core/**/dossier*` and for `dossier/*` returned nothing. I followed the structured-output tool's field set instead.

## What I checked

- `.factory.json:115-123` enables the `factory-dossier` lane with a `research` activity. Its effect is `mutate-branch`.
- `.factory.json:174-177` sets the dossier branch prefix to `dossier/issue-`.
- `.factory.json:56-61` routes the dossier stage to the `sonnet` model with `maxTurns` 25.
- `AGENTS.md` exists. I didn't read it, because there was no issue to apply its conventions to.

## Options, trade-offs and verification

None. Any recommendation without the issue text would be a guess. That breaks the rule that every recommendation be grounded in a `path:line` citation or authoritative documentation.

## Left undone

- The issue-specific research, the option comparison and the existing-fix check.
- Applying the human-gated label and commenting on the issue. This run exposes no tool for either, so a person needs to do it.

## Next step

A person should re-run the lane with the issue number or body. They should also confirm that the dossier schema is committed to the default branch.
