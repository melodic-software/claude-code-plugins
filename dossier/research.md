# Research dossier: blocked, no issue specification

## Status
No research was performed. A person needs to decide how to proceed.

## What was checked
- `.factory.json:115-122` enables the `factory-dossier` lane with an `explore`, `research` and `prototype` activity. The `research` activity has effect `mutate-branch`.
- `.factory.json:174-177` sets the dossier branch prefix to `dossier/issue-`.
- `.factory.json:56-61` routes the dossier stage to the `sonnet` model at medium effort, with a 25-turn limit.
- A glob for `dossier/*` and `packages/factory-core/src/slices/dossier/*` found no files.
- A glob for `**/dossier-research.schema.json` found nothing.

## Why this is blocked
1. The run gave me no issue number, title or body. Every finding has to be grounded in the issue's requirements, so I can't write grounded options, constraints or verification criteria.
2. The schema file named in the task is not in this checkout. I could not check the output against it.
3. No issue was identified, so I did not check whether the default branch already satisfies it. `existing_fix_detected` is `false` only because nothing was assessed.

## Not done
- Comparison of approaches and trade-offs.
- Security boundaries.
- Verification criteria.
- Standards and contract citations.

## Needed from a person
- The issue number or body.
- The location of the dossier-research schema, or confirmation that it hasn't been added yet.
- Applying the repository's human-gated label to the issue. I can't apply it from this read-only run. I also did not post a report on the issue, because I have no issue to post to.
