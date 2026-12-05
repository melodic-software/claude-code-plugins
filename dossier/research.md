# Research dossier

## Status: blocked, no research performed

This lane could not produce grounded research.

## What was missing

1. **No issue specification.** The prompt named the lane and its rules but gave no issue number, title or body. Without them I can't pick design questions, compare approaches or check whether the issue is already fixed.
2. **The output schema is not in this checkout.** `packages/factory-core/src/slices/dossier/dossier-research.schema.json` has no match in the repository. The output above follows the fields the structured-output tool defines, not that file.

## What I checked

- `.factory.json:115-122` enables the `factory-dossier` lane with the `explore`, `research` and `prototype` activities. The `research` activity is declared with effect `mutate-branch`.
- `.factory.json:174-177` sets the dossier branch prefix to `dossier/issue-`.
- `.factory.json:20-29` sets the context budget for `AGENTS.md` to 8 KB. I did not read `AGENTS.md` or any local ADRs, because without an issue there was nothing to look up in them.
- `dossier/` has no files in this checkout.

## Options and trade-offs

None. Any recommendation would be a guess and would break the rule that every claim carries a citation.

## Needs a person

A person needs to re-dispatch this lane with the issue content, or apply the repository's human-gated label. I have not applied any label or posted a comment: this run only has read tools, so I couldn't. I wrote no files and ran no mutating commands.
