# The Merge-Risk line and dependency reviews: line format

Each arm records the head's merge-risk rating in a lanes App comment on the pull request (owner
decision Q57, #13657: record ratings so revert rates per risk level can be measured, and wire
`demote` into no gate yet). The comment's first line is a marker naming the head and the lane run
that opened the pull request, and its second is the line:

```text
<!-- merge-risk-line head=<sha> lane=<lane> run=<run id> -->
Merge-Risk: max=<level> demote=<bool> head=<sha> rubric=<review plugin version> rater=<model> checker=<model>
Merge-Risk: unrated reason=<pending|no-run|no-rating|invalid|unreadable|over-budget>
```

`lane` and `run` come from the pull request's `<lane>/issue-<n>-<run id>-<attempt>` branch
(`merge-risk-line.mjs` `producerOf`); a marker for any other branch, or written before they were
added, has neither. `/work-items:measure-delivery --merge-risk` joins the record to the post-merge
failure signals.

- **Where the rating comes from.** `pr-rate-merge-risk.yml` runs on pr-verify's trigger as its own
  run, so a PASS never waits on it and it never waits on a PASS, for each open, non-draft lanes App
  head that passes pr-require-checks or fails it only on ci-status's holds, `Require a pr-verify
  pass on this head` among them (`resolve-pr.mjs` reads the run as pr-verify does). It reads the pull request with pr-verify's base-side steps
  (`resolve-pr.mjs` with `RATED_WORKFLOW_PATH` and `RATED_ARTIFACT_PREFIX`, the trigger gate,
  `select-trusted-text`), writes `/review:merge-risk`'s `--dir` files (`pr-merge-risk/input.mjs`),
  and runs the skill and its blind checker on `run-claude-cli` under `dontAsk`, as the `pr-verify` role
  on the three legs every model lane runs, one credential per job: `rate-merge-risk` on
  `PR_VERIFY_CLAUDE_API_KEY` (skipped while its credit stop is recent, `check-key-credit`), then
  `rate-merge-risk-subscription` on `PR_VERIFY_CLAUDE_CODE_OAUTH_TOKEN`, then
  `rate-merge-risk-fallback` on `FALLBACK_CLAUDE_CODE_OAUTH_TOKEN`, each after the one before
  handed off or found its credential empty. Each later job repeats every step from a fresh
  checkout. `pr-merge-risk/write-rating.mjs` checks the result's
  shape, recomputes `max` (the highest `level` or `checker_level`) and `demote` (`max` HIGH or
  CRITICAL), takes `rater` and `checker` from the execution file's main-thread and subagent
  models, and uploads `pr-merge-risk-<pr>-<head>` for 7 days. A head already rated by a run of
  that file on main is not rated again. The skill's frontmatter pre-approves bare Read once it
  runs, so the workflow's deny rules bound what the model reads: `.base`, the runner's temp
  directory, the home's credential and Claude files, and `/proc`, `/sys` and `/etc`.
  `--restricted` keeps the file tools inside the workspace, which holds only the data directory,
  the plugin copy and `.base`.

- **Its model.** The `merge-risk` route of [Models](../operations/models-routing.md). The profile's `subagent-model` sets
  the checker's model with `CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1`, over the agent file's pin; the
  checker's effort stays its agent file's (owner decision Q1).

- **How the arm writes it.** Just before an arm, after the pin, `enable-auto-merge.mjs`
  (`merge-risk-line.mjs` `recordMergeRisk`) finds that artifact by exact name, counts it only from
  a run of `pr-rate-merge-risk.yml` on main started by `workflow_run` in this repository, checks
  it again, and builds the line from closed values alone. With no artifact, a run of that file
  still going for the head is `pending`, a finished one `no-rating`, none `no-run`. It then reads
  the pull request's comments the arm already listed, and lists none again. When the lanes App's
  newest marker comment names this head and lane run and holds this line, or holds a rated line
  while this one is `unrated`, it writes nothing, so a later failed read never overwrites a rating; when it
  names this head with another line (`pending` before the rating landed, or another rating), it
  edits that comment. When that comment was edited by anyone other than the lanes App (its
  `editor`, or an editor that does not read, with `lastEditedAt` set) it is no longer the App's
  text, and the arm posts a new comment, as it does in any other case; the App's own edit keeps
  it trusted. The comment is the App's own text, so it records the rating on every armed pull
  request, whoever wrote the body. It never edits the pull request body.
