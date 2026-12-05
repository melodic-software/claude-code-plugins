# Explore dossier: blocked, no issue input

## Status
No exploration was performed. This run is unattended, so nobody could answer questions about the missing input.

## What was missing
- The issue specification the harness should have staged was not available. A glob for `dossier/**` returned no files, and no issue text was in the prompt.
- `packages/factory-core/src/slices/dossier/dossier-explore.schema.json` could not be found. A glob for `**/dossier-explore.schema.json` returned nothing. This output follows the structured-output tool's schema instead.

## Existing-fix check
Not done, because there was no described bug or feature to check. `existing_fix_detected` is false only because nothing was checked, not because the issue is unfixed. The `verify-existing-fix` pivot is not triggered.

## Needed from a human
- Re-run the lane with the issue title and body staged.
- Confirm the schema path, or check that the checkout includes `packages/factory-core`.
- Apply the repository's human-gated label to this issue or PR. I cannot post comments or apply labels from this lane, so this still needs doing.

## Repo context
The default branch HEAD is `3bd2d6c3 chore(release): release 7 plugins (#21226)`. This is the only repository state I looked at.
