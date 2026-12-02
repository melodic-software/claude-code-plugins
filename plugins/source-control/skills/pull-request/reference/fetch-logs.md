# Fetch CI logs (`/source-control:pull-request fetch-logs <pr|run> [--raw|--job <job-id>]`)

Public action for failed-CI evidence, a tiered fetch chain: cheapest signal first, escalating only when the lower tier is insufficient. Consumers say what they want; the skill picks the internal helper from the flags.

**Behaviors:**

| Invocation | What it returns | When to use |
|------------|-----------------|-------------|
| `fetch-logs <pr-number>` (default) | `::error::` + `::warning::` annotations across all failed jobs | First-pass. Usually enough to identify the cause |
| `fetch-logs <pr-number> --failed` | Annotations from failed jobs only | When the run has many jobs and noise is a concern |
| `fetch-logs <run-id> --raw` | Full CI log archive, dumped in scope | When annotations are sparse / missing. Debug-grade detail |
| `fetch-logs <run-id> --job <job-id>` | Plain-text log of one job | Targeted dive after seeing which job failed |

`<pr-number>` and `<run-id>` are interchangeable; given a PR number, the skill resolves its latest run.

**Composition with `monitor`:** `monitor` invokes this action on CI failure. Direct `fetch-logs` is for ad-hoc post-mortem (e.g., a closed PR's CI failure, auditing a green run for warnings).

**Implementation note:** this action delegates to the bundled, private `fetch-annotations.sh` and `fetch-failed-logs.sh` scripts. Consumers must not cite script paths; use this action.
