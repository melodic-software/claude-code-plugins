# Review criteria

Repository review rules CI does not enforce, one concern per row:

| File / Target | Applies when the change touches |
|---|---|
| [`REVIEW.md`](https://github.com/melodic-software/standards/blob/main/REVIEW.md) | anything (org-wide criteria) |
| [root `REVIEW.md`](../../REVIEW.md) | a plugin manifest, or a call that fetches many items; CI appends it to the org-wide criteria |
| [`findings.md`](findings.md) | anything: Suggestion-severity cap per review |
| [`skills-and-agents.md`](skills-and-agents.md) | skill or agent text, or a standing instruction |
| [`comments.md`](comments.md) | code comments |
| [`evals.md`](evals.md) | eval cases, or a change requiring an eval run |
| [`hooks.md`](hooks.md) | a hooks module or hook matching |
| [`linters.md`](linters.md) | linter/formatter versions or config |
| [`tests.md`](tests.md) | tests whose fixtures stand in for external tool/API output |
| [`policy.md`](policy.md) | 4-axis review policy (Risk, Architecture, Decisions, Break-glass), owner threat model, merge holds, and takeover set |
| [`source-control.md#post-pr-triage`](../conventions/source-control.md#post-pr-triage) | work on an open pull request |
| [`untrusted-content`](../contracts/untrusted-content/README.md) | text ingested from web pages, tracker items, or tool output |
| [`lane-output-format.md`](../../lib/references/loop-lane/lane-output-format.md) | code a lane posts through (PR comments, checks, step summaries, logs) |
