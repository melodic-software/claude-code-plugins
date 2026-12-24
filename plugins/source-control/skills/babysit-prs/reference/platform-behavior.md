# Platform Behavior

What GitHub, git and Python do that the engine scripts have to work around. Each row names the code
that depends on it. "Observed" means that the behavior was seen and no linked page states it.

| Behavior | Where it matters |
|---|---|
| GitHub answers [404 for a private resource the token cannot read](https://docs.github.com/en/rest/using-the-rest-api/troubleshooting-the-rest-api#404-not-found-for-an-existing-resource), so a 404 means "no file" only when the repository root is readable | `babysit_repo_config._fetch_file` |
| The terms of service bar [sharing tokens to exceed a rate limit](https://docs.github.com/en/site-policy/github-terms/github-terms-of-service#h-api-terms), so a lane token out of budget holds the pull request | `babysit_merge_evidence.lane_evidence` |
| A `PUT` of issue field values [replaces every value on the issue](https://docs.github.com/en/rest/issues/issue-field-values#set-issue-field-values-for-an-issue), so one field is set with `POST` | `babysit_merge_policy_issue_status.issue_status_write` |
| A concurrency group keeps one run pending and [cancels it when a newer one arrives](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency). Such a run has no job and is no signal | `babysit_postmerge_ctx_runs` |
| A job with [no `permissions:`](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#permissions) runs on the repository default, which a pull request cannot show | `diff_risk`, `babysit_review_evidence._readonly_workflow_text` |
| The timeline seems to place a commit by its date, not its push (UNVERIFIED: no GitHub page states either). A commit pushed after a queue removal can then sort before it, which only adds to the removal count | `babysit_merge_queue._failed_removals` |
| [`git worktree prune`](https://git-scm.com/docs/git-worktree#Documentation/git-worktree.txt-prune) takes no path and drops every stale record, so one record is dropped with `git worktree remove <path>` | `prune_babysit_worktrees.prune_repo_worktree_records` |
| Without `re.ASCII`, Python folds `U+017F` to `s` and JavaScript's `i` flag does not, so label patterns that both sides read set it | `babysit_verify_evidence_trust_admission.one_source_label` |
| The repository activity API [has no `page` parameter](https://docs.github.com/en/rest/repos/repos#list-repository-activities), so the next page comes only from the `after` cursor in the `Link` header | `babysit_merge_policy_gh._get_pages` |
| The contents API [follows a symlink inside the repository](https://docs.github.com/en/rest/repos/contents#get-repository-content) and answers with the target's content. Above 1 MB it serves only the raw media type, and there `gh` rewrites control characters (observed) | `babysit_merge_policy_types._SymlinkAtError`, `babysit_merge_policy_dependabot_files._raw_at` |
| The checks API [cannot delete a check run](https://docs.github.com/en/rest/checks/runs), so a count recorded on one outlives the artifact it came from | `babysit_gh_main_reviews.collect_main_review_critical` |
| Whoever creates a check run sets its `details_url`, so the URL alone does not prove which job made it. An Actions job and its check run share one id | `babysit_merge_reruns.job_backs_check` |
| GitHub links a commit to an account [by its author email](https://docs.github.com/en/pull-requests/committing-changes-to-your-project/troubleshooting-commits/why-are-my-commits-linked-to-the-wrong-user), which anyone can set, so an author counts only on a verified commit or beside the push history | `babysit_merge_policy_files._own_commit`, `babysit_dependabot.push_refusal` |
| A reaction carries [no author association](https://docs.github.com/en/rest/reactions/reactions), so it cannot be tied to a maintainer | `babysit_merge_autopilot._decision_default_ratified` |
| GitHub documents rate limits as [403 or 429 over REST](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api#exceeding-the-rate-limit), so a `Retry-After` on a 5xx is a server error | `babysit_gh_rate_stops.server_error_hold` |
| `gh pr merge` on a merge-queue base [queues the pull request or arms auto-merge](https://cli.github.com/manual/gh_pr_merge) instead of merging, and exits 0 (observed) | `babysit_merge_queue.report_queue_routing` |
| `gh pr view --json reviews` gives a review author as a bare login, with no `__typename` and without a bot's `[bot]` suffix (observed). REST carries the type | `babysit_gh_reviews.rest_hydrate_reviews` |
| `gh pr view --json statusCheckRollup` names no event and no app (observed) | `babysit_checks.classify_checks` |
| `gh repo list` and `gh pr list --json` run over GraphQL. `gh search prs` runs over REST, so it still works where GraphQL is refused (observed) | `babysit_gh_pulls.discover_prs` |
| `gh api` exits 1 for every failed response, so only its message (`HTTP 404`) tells a refusal from an outage (observed) | `babysit_gh_seam.gh_http_status` |
| GitHub labels a reused branch's older runs with the pull request open on it now (observed), so the listing is bounded by the pull request's `created_at` | `babysit_gh_lanes.collect_lane_runs` |
| The jobs API can list a completed job's steps empty or cut short, and a later read may show them (observed) | `babysit_postmerge_runs._attempt_settled`, `babysit_postmerge_ctx_checks.failing_suites` |
| A listing can carry fewer items than its own `total_count` (observed), so a short one is refused | `babysit_postmerge_gh._paginated` |
| A timeline connection's `totalCount` counts every item, not only the `itemTypes` asked for (observed), so only `hasNextPage: false` shows that the read is whole | `babysit_merge_evidence_edits._force_pushed_heads` |
| The merge queue reports an App's enqueuer as a `User` (observed), so a person is recognized by account id | `babysit_merge_policy_adoption.requeued_by_person` |
| A check suite's `created_at` is set when a push arrives (observed), unlike a commit's dates, which its author sets | `babysit_merge_policy_adoption._head_last_seen` |
| A `userContentEdits` node's `diff` holds the whole body after that edit (observed) | `babysit_review_evidence._marker_revisions` |
| GitHub can return a comment body with CRLF line ends or trailing whitespace (observed), so neither counts as a change | `babysit_merge_escalation_text._normalized` |
| [`git -C <path>`](https://git-scm.com/docs/git#Documentation/git.txt--Cltpathgt) searches upward, so in a directory that lost its `.git` pointer it answers for an enclosing checkout | `prune_babysit_worktrees.worktree_toplevel` |
| `git worktree remove` can succeed while a Windows file lock keeps the directory on disk ([#816](https://github.com/melodic-software/claude-code-plugins/issues/816)) | `prune_babysit_worktrees.remove_worktree` |
| On Windows Python writes redirected output in the ANSI code page, so other characters raise `UnicodeEncodeError` until the stream is [reconfigured](https://docs.python.org/3/library/io.html#io.TextIOWrapper.reconfigure) to UTF-8 | `babysit_util.configure_stdio` |
| Windows reports a path below a regular file as not found, where POSIX reports `ENOTDIR` | `babysit_gh_rate_stops._under_a_file` |
| Events made with `GITHUB_TOKEN` [start no workflow run](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow#triggering-a-workflow-from-a-workflow), with few exceptions. The toggle to draft and back must start a review, so it needs another token, such as the lane App's | `babysit_whole_review.toggle` |
| A compare read without paging [lists at most 250 commits](https://docs.github.com/en/rest/commits/commits#compare-two-commits), so a longer one is read again in pages | `babysit_merge_policy_carry._whole_commits` |
| A pull request updated during a paged read sorted by update time moves to page 1 and can be missed, so page 1 is read again at the end | `babysit_merge_policy_queue._merged_since` |
