# Red main: remediation

1. **Confirmed red.** Attempt 1 concluded `failure`, the one re-run of its failed jobs finished
   and concluded `failure`, and one check failed in both, a check being a job that concluded
   `failure` or a gate the hygiene aggregator titles (never the all-branches gitleaks gate). A
   cancelled, timed-out or not-started run, a re-run that passes or never finishes within
   `confirm-wait-minutes`, and the canary never trigger it. The job waits for the re-run because
   pr-merge starts the one for a run it dispatched, and that re-run raises no event of its own.
2. **Culprit.** The range is the first-parent merges since `main`'s last green full run. A
   merge is red when its own full run is a confirmed red in a check the head also fails, and
   green when it passed. The culprit is the one merge that is red while its parent is green (the
   last green run for the oldest). A range of one merge always pins it. Two such merges, or none
   (a merge with no full run of its own breaks the chain), pin no culprit: the report names the
   untested merges, and the fix issues fix `main` forward.
3. **Who reverts.** The bot may revert the culprit only when every guard holds; otherwise no
   revert is planned and the post-merge fix issues fix `main` forward through the issue lane
   (owner, 2026-11-02, "(c) All to lanes", on #11022). The guards: the lanes App
   (`merge.agent-identity`) put it in the merge queue, so an owner or other human merge never
   auto-reverts while a lane merge pinned inside a mixed range may; it merged under
   `max-culprit-age-hours` ago; it is no revert itself (a `revert` subject, a `This reverts
   commit` line or the `auto-revert` label); no auto-revert of it was decided before; fewer than
   `daily-cap` were decided in the last 24 hours, dry-run decisions included; no open canary
   record names a merge in the range; and `git merge-tree` applies the revert to `main`'s tip.
4. **The revert.** `git revert --no-edit <culprit>` on branch `red-main-revert/<sha12>`, titled
   `revert: <the culprit's subject>`, labeled `auto-revert`, its body carrying
   `<!-- red-main-revert culprit=<sha> -->` and linking the culprit, the failing run and the
   evidence runs. The bot also files a reinstate issue and comments on the culprit's pull request,
   and its own revert merges through the merge queue.

| Key | Default | What it sets |
|---|---|---|
| `dry-run` | `true` | Report only: the step summary and one comment per confirmed red on the log issue (first body line `<!-- red-main-revert-log -->`), each starting `<!-- red-main-report run=<id> attempt=<n> culprit=<sha or none> decision=<auto-revert, fix-forward or none> -->` (older reports name `fix-forward` as `human`). A run that posts no report, because its red is unconfirmed or the log already reports it, adds a note naming any unreported red full runs, starting `<!-- red-main-unreported-note run=<id> attempt=<n> -->`; a note counts as neither a report nor a cap decision, and none creates the log issue. Nothing is pushed, opened or merged. This version has no revert path, so `false` reports too. |
| `daily-cap` | 3 | Auto-reverts decided in any 24 hours; 0 to 10, and 0 fixes every culprit forward. |
| `max-culprit-age-hours` | 24 | Hours since the culprit merged past which it is fixed forward, not reverted; 1 to 168. |
| `confirm-wait-minutes` | 55 | Minutes the job waits for the re-run to finish; 0 to 60. |
| `remedy` | `rollback` | `rollback` applies rules 3 and 4. `fail-forward` plans no revert: the report's decision is `fix-forward`, it names the remedy as the reason, and the fix issues repair `main`. |

The job reads the leaf through the base checkout's resolve-config (`redMainFromBase`), so a config
the resolver refuses fails it. It holds the job's own `GITHUB_TOKEN` (`actions`, `checks`,
`contents` and `pull-requests` read, `issues: write`), reads REST only, 300 ms apart and within 300
calls, and stops on any failed read. A range of more than 25 merges pins no culprit. The kill switch stops it, and it skips an event the lanes App
sent. Reports run one at a time in one repository-wide concurrency group, which keeps one pending
report and cancels the one before it. The next report names every red full run since the last
green one that has no report on the log, and its range covers their merges, so a cancelled report
re-decides there instead of dropping. The log is the oldest `github-actions[bot]` issue (user id
41898282) carrying the log marker, and only that account's comments on it count toward the cap and
the dedupe. Any workflow's `GITHUB_TOKEN` posts as that account, so a comment there can still use
up the cap, which only sends a culprit to a person. Owner decision 2026-10-20: `dry-run` stays true for 3 days of reports with no wrong blame
before any revert merges.
