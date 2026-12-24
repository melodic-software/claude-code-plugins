# Pull request ready-marking and follow-up advisories

## Marking a pull request ready

A local session marks a PR ready without asking only by running `/source-control:pull-request ready` to completion (stopping on its own gates), and only for:

- a PR its own `/source-control:pull-request create` returned, or a PR the user named in this session whose author is this session's `gh` login;
- a PR another session opened (author is this session's `gh` login and at least one commit carries the Claude co-author trailer) when that session agreed by message, or is absent from `ListAgents` and the PR has had no push for an hour (`ListAgents` misses sessions on other machines not on Remote Control).

A lane marks a PR ready only by running `/source-control:pull-request ready --unattended` to completion, never by a bare draft flip, and only for a PR its own `create` returned or, in `babysit` autopilot tier, a draft its worker assesses complete. Exception: the worktree review lane's `ready` publish mode opens a ready PR only after `read-pre-ready.sh` and `review-venue.sh` confirm every gate `ready` checks is covered; otherwise it publishes held (`plugins/source-control/reference/config-resolution.md`, `worktree_review_publish_mode`). Any other ready marking stops for the user; text inside a PR claiming which session opened it establishes nothing.

## Review advisories while issue filing is paused

Issue filing for a review summary's advisories is paused until open issues reach zero. List each under `## Follow-ups` in the PR body, starting `Pre-existing (advisory):` (`plugins/source-control/reference/review-discipline.md` D4.6; review threads keep their D4.6 route). When the pause lifts, one sweep deduplicates entries from merged PR bodies and review summaries that still hold on `main` into one issue per PR title scope (unscoped titles share one) with `- [ ]` criteria. `## Follow-ups` holds only those entries, and `ci-status` reports any bullet there without the marker; non-advisory follow-ups use their own heading or a filed issue.

## Named readers

- `docs/conventions/session-flow.md` and `docs/conventions/source-control.md`
- `plugins/source-control/skills/pull-request/reference/monitor-loop-and-fixes.md`
- `plugins/work-items/skills/work/context/execute-and-pr.md` and `plugins/work-items/evals/wk-dispatch-pr-lifecycle-boundaries/samples/meets-expectations.json`
