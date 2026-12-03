# gh-reads-checks fixtures

Real gh 2.106.0 answers from this repository, read on 2026-12-03 (UTC), that `lib/gh-reads-checks.test.sh`
replays. Each case directory holds one file per page of the three `commit-checks` reads, named
`<read>-<page>.json`, as the API returned it with each item cut to the fields the rollup readers use
(`lib/gh-reads-checks.sh`, `babysit_gh.rest_check_rollup`, `monitor-poll.sh`, the merge guard):

| Read | Fields kept |
|---|---|
| `runs` | `total_count`; per workflow run `id name event check_suite_id head_sha status conclusion run_attempt created_at` |
| `check-runs` | `total_count`; per check run `id name head_sha status conclusion started_at completed_at details_url check_suite.id app.id app.slug` |
| `status` | `state sha total_count`; per status `id context state created_at updated_at target_url` |

Page `<n>` of a read came from `gh api '<url>&page=<n>'` through `lib/gh-reads.sh`, with `<url>`:

- `runs`: `repos/melodic-software/claude-code-plugins/actions/runs?head_sha=<sha>&per_page=100`
- `check-runs`: `repos/melodic-software/claude-code-plugins/commits/<sha>/check-runs?per_page=100`
- `status`: `repos/melodic-software/claude-code-plugins/commits/<sha>/status?per_page=100`

| Case | Commit | Pages (runs, check-runs, status) | What it shows |
|---|---|---|---|
| `rerun` | `7ae59442206a17fe78ecbb52135196766e287e5c` | 1, 1, 1 | Workflows re-run up to attempt 4; the check-runs read returns only each check's latest attempt. One job name (`Check Kill Switch`) in two workflows. Two commit statuses. |
| `pr-head` | `2526b01432e8cc5a12b5d736e7006723fe422622` | 1, 1, 1 | Re-runs across check suites: 77 check runs that gh pr checks shows as 50. |
| `startup-failure` | `9640d427d8ec4262753781b6e363793b5c5ec4a5` | 1, 1, 1 | Two `PR Test Platforms` runs ended `startup_failure` and left no check run. Four pushes of `PR Require Checks` on one commit: a run cancelled at 15:38:19 against a newer run's skip completed at 15:35:09 (`Mark Lanes`, `Lint Repo Tree`). No statuses. |
| `main-push-events` | `25d2c3d93a497f74f60afb32c0d2bb4d75caaf5f` | 2, 7, 1 | A default-branch commit: 123 workflow runs, 668 check runs; one workflow (`Release Publish Plugins`) on `push` and `workflow_run`; workflows whose run name changes per run. |

No commit of this repository had more than 2 statuses or a `stale` check run; the bucket table in the test
covers both states.

`gh-pr-checks.json` in `rerun` and `pr-head` is gh's own verdict on the same commit, the test's oracle:
`gh pr checks <pr> -R melodic-software/claude-code-plugins --json name,workflow,event,bucket,state,startedAt,completedAt`,
sorted by workflow, event and name, for pull requests 20767 (`rerun`) and 20788 (`pr-head`), whose head was the
case's commit.

## Edited pages

Cases no recorded commit shows edit one item of a recorded page; the file name names the edit, and the test
serves it in place of the recorded page.

| File | Edit |
|---|---|
| `rerun/check-runs-1.edit-conclusion-null.json` | check run 143910097588 (`CI Status`): `conclusion` null |
| `rerun/status-1.edit-context-pr-verify-state-failure.json` | status 60504712911: `context` `pr-verify` (a second status for that context), `state` `failure` |
| `startup-failure/check-runs-1.edit-app-gitguardian.json` | check run 143588516759 (`CI Status`): `app` the GitGuardian app |
| `startup-failure/check-runs-1.edit-status-in_progress-conclusion-completed_at-null.json` | check run 143588516759 (`CI Status`): `status` `in_progress`, `conclusion` and `completed_at` null, as a run still in progress reads |

## Queue

`queue-50-prs.json` is the 50 most recent pull requests' rollups, for timing a classifier over a queue. One
50-PR read failed twice with HTTP 502, so it is two reads of 25 joined in order:

- `gh pr list -R melodic-software/claude-code-plugins --state all -L 25 --json number,headRefOid,statusCheckRollup`
- the same with `--search 'created:<2026-12-02T20:55:39Z'`, the creation time of the oldest pull request in the first
