# Review criteria

Repository review rules CI does not enforce, one concern per row:

| File / Target | Applies when the change touches |
|---|---|
| [`REVIEW.md`](https://github.com/melodic-software/standards/blob/main/REVIEW.md) | anything (org-wide criteria) |
| [root `REVIEW.md`](../../REVIEW.md) | plugin manifests, bulk-call cost, findings cap, code comments, linters, and test fixtures; CI appends it to the org-wide criteria |
| [`skills-and-agents.md`](skills-and-agents.md) | skill or agent text, or a standing instruction |
| [`evals.md`](evals.md) | eval cases, or a change requiring an eval run |
| [`hooks.md`](hooks.md) | a hooks module or hook matching |
| [`policy.md`](policy.md) | 4-axis review policy (Risk, Architecture, Decisions, Break-glass), owner threat model, merge holds, and takeover set |
| [`source-control.md#post-pr-triage`](../../config/source-control.md#post-pr-triage) | work on an open pull request |
| [`untrusted-content`](../../lib/references/untrusted-content.md) | text ingested from web pages, tracker items, or tool output |
| [`lane-output-format.md`](../../lib/references/loop-lane/lane-output-format.md) | code a lane posts through (PR comments, checks, step summaries, logs) |
