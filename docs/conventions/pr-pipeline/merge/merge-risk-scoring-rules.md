# The Merge-Risk line and dependency reviews: scoring rules

- **Why a comment.** A merge queue ignores a commit body given at arm time: GraphQL's
  `enablePullRequestAutoMerge` documents `commitBody` with "when merging with a merge queue any
  input value for commit message is ignored"
  ([Pull requests, EnablePullRequestAutoMergeInput](https://docs.github.com/en/graphql/reference/pulls),
  read 2026-11-06), so only the pull request body could carry the line into the squash commit
  (`squash_merge_commit_message=PR_BODY`). A body edit would be a `pull_request: edited` event,
  which starts a contract-only pr-require-checks run whose completion starts pr-verify,
  pr-rate-merge-risk and pr-review-main runs that only confirm answers already
  given, about 36 `GITHUB_TOKEN` core calls per arm (the job-call records of the five body edits
  from 04:53 to 05:38 UTC on 2026-11-12), and the queue would wait about 50 seconds for that run's
  `ci-status`: run 42173684490 (2026-11-06, every lane job skipped) reported `ci-status` 50
  seconds after it started, and the 11 short successful pull request runs in that hour's listing
  took 37 to 58 seconds. A comment starts none of these, so the record is a comment and the
  squash commit does not carry it.

- **What it costs the merge.** The arm itself waits at most about 40 seconds: the reads have 15
  seconds, the comment write 5, and the artifact download runs `gh` and `unzip`, each capped at 8
  seconds, which that timer cannot cut short. Any error or timeout records `unrated` or skips the
  write, and the arm goes on. Each arm makes at most one comment write, and a head gets at most
  one comment unless anyone other than the lanes App edited its record; there is no write when the head's record already
  holds the line or a rating. Its `issue_comment` event starts
  `intake-label-outside-actor-activity` and `intake-reenter` runs whose jobs skip a bot's comment, as they do
  for the pin. Nothing in the pipeline reads the record back: no gate, hold or rung. Not while
  `merge.report-only` is true. A session that merges a lanes App pull request does read it,
  or the rating artifact for that head when the pull request was never armed
  (`/source-control:pull-request merge`).

- **Telemetry.** The rating run writes one `pr-merge-risk` lane-outcome record (outcome, class,
  `durationMs`, `costUsd`, models), and each arm logs a `merge-risk` notice
  (`pr=<n> head=<sha> merge-risk=<rated|unrated:reason> read-ms=<n>`, plus
  `write=<no-pull|write-failed>` when that kept the record unwritten) and adds the token to the step summary.

- **Finding a merged pull request's rating.** A squash commit's subject ends in `(#N)`, and a
  revert's subject quotes it. For a revert study, take `N`, read pull request N's comments, and
  take the lanes App's newest comment whose first line is the marker for the head that merged,
  skipping any edited by anyone other than the lanes App (`editor`, when `lastEditedAt` is set);
  its second line is the rating. A pull request armed before the record moved carries the line as
  its body's last line instead, and so does its squash commit, which GitHub wraps over 72
  characters into one `Merge-Risk:` line and the `key=value` lines after it: join them up to the
  next blank line.

## Review-only dependencies

A non-major release of a hijacked package passes tier `auto` on a green `ci-status`. A dependency
that runs inside a job holding a secret or a write token is therefore listed in the standards
Dependabot policy's `autoMerge.reviewOnly` (melodic-software/standards
`components/dependabot-policy/policy.json`). pr-unblock reads it from the standards checkout
(`STANDARDS_DIR`); the pr-merge gate reads it from the repository `standards_repository` names in
the source-control config at the base and at the default branch head, where an entry either side
lists matches and either side unreadable makes it unreadable. No lane reads a
`.github/standards/` copy:
