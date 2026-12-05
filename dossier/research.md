# Research dossier

## Status: blocked, no research performed

This lane ran unattended and read-only. It could not do the research, for two reasons.

1. **No issue specification.** The prompt names an issue but includes no number, title or body. There is nothing to ground options against, and guessing would invent requirements.
2. **Schema not found.** `packages/factory-core/src/slices/dossier/dossier-research.schema.json` is not in this checkout. A glob for `packages/factory-core/**/dossier*` returned no files, and `dossier/` does not exist. I could not check this output against the schema, so the field names follow the output tool's definition.

## What was checked

- `.factory.json:115-122`: the `factory-dossier` lane is enabled. Its `research` activity has effect `mutate-branch`.
- `.factory.json:174-177`: dossier branches use the prefix `dossier/issue-`.
- `.factory.json:56-61`: the dossier stage routes to the `claude` adapter on `sonnet`, with effort `medium` and `maxTurns` 25.
- `.factory.json:22-29`: the context budget for `AGENTS.md` is 8 KB. I did not read `AGENTS.md`, because there was no issue to apply it to.

## Options, trade-offs and verification criteria

None. They need the issue text.

## Existing-fix check

I did not assess this. `existing_fix_detected` is false only because there was nothing to evaluate.

## Needed from a human

- Provide the issue number and body, then re-run the research lane.
- Confirm where the dossier schema lives.
- Apply the repository's human-gated label. I could not apply it myself in this read-only run.
