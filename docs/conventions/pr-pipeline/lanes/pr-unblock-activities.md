# The pr-unblock activity workflows

The `pr-unblock` lane runs each activity in its own workflow, `pr-unblock-<activity>.yml`, whose
file stem is its lane id: `pr-unblock-resolve-conflicts`, `pr-unblock-sync-shared-copies`,
`pr-unblock-fix-test-scope`, `pr-unblock-address-feedback`, `pr-unblock-review-dependency` and
`pr-unblock-fix-ci`. The dispatchers send each activity to its own file with `pr-number` and
`dispatcher-run-id` and no `activity` input. Elsewhere in this document `pr-unblock` names all of
them. Each file keeps the `pr-unblock` role and its `PR_UNBLOCK_*` secrets, the
`pr-unblock/<activity>` commit statuses, the `Lane-Activity: pr-unblock/<activity>` trailers and the
`<!-- pr-unblock:... -->` markers. Its workflow concurrency group is `pr-unblock-<activity>-<n>`.

**Check-run names.** A run of `pr-unblock-<activity>.yml` posts its checks as
`pr-unblock-<activity> / <leaf>`, such as `pr-unblock-fix-ci / apply-patch`. Where this document or
[`pr-run-activity.md`](../pr-run-activity.md) names a check run `pr-unblock / <leaf>`, read
`pr-unblock-<activity> / <leaf>` for the activity that posts it.

**Switches.** `CLAUDE_LANES_DISABLED` and `CLAUDE_LANES_REPO_DISABLED` stop every lane. A lane's
own block, `lanes.pr-unblock-<activity>.enabled: false`, stops that lane: its model jobs at the
lane gate, and its writes at resolve-config, which turns every slot of the lane off. Turning the
whole family off takes all six blocks, or the global switches.
