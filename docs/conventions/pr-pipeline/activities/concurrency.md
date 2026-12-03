# Concurrency

| Scope | Rule | Set by |
|---|---|---|
| Triggers of one PR's `pr-unblock` activity | A newer dispatch replaces one still waiting; a running one finishes | workflow group `pr-unblock-<activity>-<n>`, `cancel-in-progress: false` |
| Within one run | Leaves run in slot order: `publish-feedback` after `address-feedback` once its skill ran; `report-escalation` after the others, and only when one escalated | the caller's `needs:` |
| Across PRs | Unbounded: every group is per PR | group names |
| Within one PR, across write lanes | One queue: a write job waits for the one ahead and never cancels it | job group `pr-pipeline-write-<n>`, `queue: max`, on every write caller job |
| `pr-unblock-dispatch` | One run at a time; a push cancels the run going, and a tick or hand run waits behind it; any newer run replaces one still waiting | workflow group `pr-unblock-dispatch`, `cancel-in-progress: ${{ github.event_name == 'push' }}` |
| `pr-dispatch-feedback` `dispatch` | One Dispatch job per group at a time: one per pr-verify run, one for all sweeps, and one per reviewed head otherwise; waiting jobs queue and none is replaced. Post Verify Notes and Rerun CI Status join no group | job group `pr-dispatch-feedback-verify-<run id>`, `-sweep` or `-<head SHA>` on `jobs.dispatch`, `queue: max` |
| `pr-merge` `enable-auto-merge`, across PRs | One run at a time, sweeps and verdict wakes alike, since the lane-room check is not re-read after arming; none is cancelled. A waiting sweep (scheduled, or an unscoped hand run) does the work of any run but one scoped to a PR; only a newer run scoped to the same PR does that one's work, since a sweep is not sure to arm the scoped PR. At the measured peak of 31 `pr-verify` completions in 15 minutes, all of them wakes (as of 2026-11-03; recheck when the wake rate or the job's ceiling changes), the job's 44-minute ceiling queues about 91, under GitHub's cap of 100 queued runs ([Control the concurrency of workflows and jobs](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency)); a run past the cap leaves its PR to the next scheduled run | job group `pr-merge-enable-auto-merge`, `queue: max` |

The write group sits on each caller job, behind an `if:` that leaves out the lanes App's own
`pull_request` events, so a lane's push never queues a job in it.
