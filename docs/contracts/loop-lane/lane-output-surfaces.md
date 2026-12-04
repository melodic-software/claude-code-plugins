# Lane output surfaces

Per-surface limits and structure for [`lane-output-format.md`](lane-output-format.md). Our limits sit under GitHub's hard API limits linked in each section.

## PR comment

**Holds**: results a person on the PR must act on (finding, stop, hold, answer).

**Limit**: 15 visible lines and 1,500 characters (`<details>` content excluded).

**Structure**:

- First line: HTML marker naming the writer, such as `<!-- post-merge-test-mutation -->` or `<!-- check-contract:linkage -->` ([`posting-lanes.md`](posting-lanes.md#workflow-lanes)), used to locate and edit in place.
- Then the heading, verdict line and bullets.
- Put long lists (all findings or files) in one `<details>` block at the end.

**Record**: comments carry no `lane-outcome` record; the record lives on the check run.

GitHub limits: [REST API, issue comments](https://docs.github.com/en/rest/issues/comments).

## Check run

**Holds**: the lane's result on head, read by agents and dispatchers.

**Limit**: `output.title` 72 characters; `output.summary` 10 lines.

**Structure**:

- `name`: `<lane> / <activity>`.
- `output.title`: the verdict line.
- `output.summary`: repeat the verdict line only if truncated in `output.title`, then bullets.
- `output.text`: records first, then a blank line, then detail, matching [`.github/actions/report-check-run/report-check-run.mjs` L117-L120](https://github.com/melodic-software/claude-code-plugins/blob/a8974fef5986e05c7c43ac645179431434052ce6/.github/actions/report-check-run/report-check-run.mjs#L117-L120).

**Record**: first line of `output.text` (`lane-outcome <json>`), written by `report-check-run` ([`.github/actions/report-check-run/action.yml` L80-L89](https://github.com/melodic-software/claude-code-plugins/blob/a8974fef5986e05c7c43ac645179431434052ce6/.github/actions/report-check-run/action.yml#L80-L89)) and read by [`.github/scripts/pr-unblock/limit-stop.mjs` L22-L28](https://github.com/melodic-software/claude-code-plugins/blob/a8974fef5986e05c7c43ac645179431434052ce6/.github/scripts/pr-unblock/limit-stop.mjs#L22-L28). Readers parse that line rather than annotations ([ADR 0087](../../adr/0087-keep-one-public-safe-lane-record-for-every-lane.md), Consequences).

GitHub limits: [REST API, check runs](https://docs.github.com/en/rest/checks/runs).

## Step summary

**Holds**: the run's result for someone opening the run page; repeats no comment or check run text past the verdict.

**Limit**: 40 lines per job.

**Structure**:

- One `###` heading per job naming lane and activity (jobs appending multiple blocks write the heading once, as [`.github/scripts/maintenance-reconcile-lost-runs/reconcile.mjs` L1489](https://github.com/melodic-software/claude-code-plugins/blob/a8974fef5986e05c7c43ac645179431434052ce6/.github/scripts/maintenance-reconcile-lost-runs/reconcile.mjs#L1489) does).
- Verdict line, then bullets.
- Table only for comparable per-item rows; long lists go in `<details>`.

**Record**: no `lane-outcome` record.

GitHub limits: [workflow commands, adding a job summary](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands).

## Live step log

**Holds**: details needed to diagnose a running or failed job.

**Limit**: 20 ungrouped lines per step.

**Structure**:

- One line per decision or result, not per API call.
- Wrap command output, API responses and long listings in `::group::<title>` / `::endgroup::` with the result in `<title>` (see `.github/workflows/pr-merge.yml` job `dispatch-post-merge-runs`).
- Emit one `::error::` or `::warning::` per distinct problem requiring action, never one per retry.

**Record**: no `lane-outcome` record.

GitHub limits: [workflow commands](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands).
