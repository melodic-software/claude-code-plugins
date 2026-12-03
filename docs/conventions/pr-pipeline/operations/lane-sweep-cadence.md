# The lane sweep: cadence

[`maintenance-audit-lane-runs.yml`](../../../../.github/workflows/maintenance-audit-lane-runs.yml) is a
`maintenance` producer: once a day (and on a manual run from `main`) it audits the last 24 hours of
this repository's lane runs and open pull requests and writes what it finds into one rolling digest
issue. It never labels an issue `agent-ready`, so nothing it writes starts work. Its scripts and tests are in
[`.github/scripts/maintenance-audit-lane-runs/`](../../../../.github/scripts/maintenance-audit-lane-runs/).

- **collect**, a script with the job's read-only token, writes one data file per unit, at most 8,
  in this order: slice A, the failed runs of each of the four workflows with the most failures, with
  failed jobs, annotations and log tails; slice D, every run of each of the two lane workflows with
  the most runs, successes included, with sampled green runs' failed steps; slice C, ten open pull
  requests by listed authors per unit, with labels, ages and head check results. Runs from forks
  never count. It lists the window workflow by workflow, busiest first: each range's first page of
  100 runs carries its run count, and a range at the listing's 1,000-run cap is halved until each
  part fits, so every run of the 24 hours is read. It stops at 350 REST calls, keeping 184 of them
  for the open pull request and issue reads and the units (the dearest mix: four slice A units and
  four slice C units), and says so: a
  workflow it read only part of is named in a warning, and its unit carries `window_complete:
  false`.

- **assess-units**, one model leg per unit, runs ci-workflows' `run-claude-cli` as the `automations` role
  on `AUTOMATIONS_CLAUDE_API_KEY`, holds read permissions only, runs with `--permission-mode
  dontAsk`, and has Read, Grep and Glob over its data and the main checkout and no shell. It takes
  the `triage-issue` route's profile. CI logs and titles reach it as data. It returns at most three
  findings, each citing at least one `path`, `line` and exact `quote` from main. A unit whose key
  leg hands off (a credit stop, a 401 or 402, or an empty key) with no permission denial is judged
  by **assess-units-subscription** on `AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN`; with
  `FALLBACK_CLAUDE_CODE_OAUTH_TOKEN` set, a unit that leg hands off (a limit stop, a credit stop, a
  401 or 402) is judged by **assess-units-fallback** on that token, which never hands off. Each leg is its
  own job holding one credential. A leg that hands off uploads a marker artifact naming the unit and
  the launcher's reason, and **collect-key-handoffs** and **collect-subscription-handoffs**, which hold no
  secret, check each marker against a closed set and build the next leg's matrix
  (`handoff.mjs`). Each unit leaves one lane record (`lane-sweep`), from the leg that saw its end.
