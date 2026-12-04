# Fixture page for https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax

- Remove `needs` edges that carry no data or ordering requirement; fan independent jobs out from the earliest common ancestor
- Trim legs that test no supported target; drop an unneeded `max-parallel`
- `fail-fast: false` where per-leg signal matters; keep true where only pass or fail matters
- Set `timeout-minutes` a margin above the job's p95
