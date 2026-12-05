# Explore dossier

## Status: blocked, needs a person

No exploration was done. The task needs a human decision before it can proceed.

## What was missing

- **Issue specification.** The prompt says the harness stages the issue and its context. I found no staged issue.
  - `Glob dossier/**` returned no files.
  - The issue-shaped files I found are eval fixtures and reference docs, for example `plugins/work-items/evals/tr-ci-first-pass-exact-fix-ready/issue.json` and `lib/issue-house-style.md`. None of them is the issue for this run.
- **Schema file.** `packages/factory-core/src/slices/dossier/dossier-explore.schema.json` does not exist in this checkout. `Glob packages/factory-core/src/slices/dossier/*` returned nothing. I used the output schema supplied with the task instead.

## Existing-fix check

Not performed, because there is no issue to compare against the code. `existing_fix_detected` is `false` only because nothing was checked. It does not show that the issue is unfixed.

The default branch HEAD is `3bd2d6c3` (chore(release): release 7 plugins, #21226).

## Requested next step

Do both of these, then re-run the explore lane:
1. Stage the issue title, body and comments for this run.
2. Confirm that the `packages/factory-core` schema path is correct, or add the file.

The run is unattended, so I could not apply the repository's human-gated label or comment on the issue. Whoever triages this should apply the label and post this note.
