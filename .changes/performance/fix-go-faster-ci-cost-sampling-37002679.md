---
bump: patch
---

### Fixed

- go-faster's `ci-cd`, `gates` and `tests` areas now time the workflows that cost the most, not whichever finished last. `findings.py ci-timing` lists up to 1000 completed runs created in the last 24 hours in one `gh run list`, ranks every workflow by its summed run minutes (`cost_ranking`), and fetches jobs for the 10 newest successful runs of the five costliest (`--window-hours`, `--now`, `--runs`, `--top`, `--job-runs`). It reports the window it covered and whether the list hit its cap, each timed workflow's `run_minutes`, and its three slowest jobs or matrix legs with their headroom against the job-level `timeout-minutes` the checkout's workflow file declares.
