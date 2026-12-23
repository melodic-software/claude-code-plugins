# GitHub: pull-request readiness

The GitHub commands behind the pull-request skill's
[readiness checklist](../../../../skills/pull-request/reference/readiness.md). The checklist owns
every gate, rule and threshold; this file holds the commands it runs.

`<owner>/<repo>` is the repository
`bash "<skill-dir>/scripts/target-repo.sh" --dir "<checkout>"` prints, `<checkout>` being the
checkout of the PR's repository the session works on, as
[ready-for-review 2.5.3](../../../../skills/pull-request/reference/ready-for-review-publish.md), "2.5.3 Review and verify the updated head"
defines it. Every command below names it, so none depends on the shell's directory. On a
triangular flow (the branch pushed to a fork, the PR opened on its upstream base), the script
resolves the checkout to the fork, so the base repository takes its place, named explicitly, as in
[create's triangular flow](create.md#open-the-pr-from-an-out-of-tree-orchestrator): the PR's
target, not the push destination.

## Discover actors

The checks list shows every check run and commit status. It is a one-off read: poll with the REST
read in [monitor.md](monitor.md#poll-checks-over-rest).

```bash
gh pr checks <pr_number> -R <owner>/<repo> --json name,state,bucket
```

The conversation (issue-level) comments, where comment-only actors post:

```bash
gh api --paginate "repos/<owner>/<repo>/issues/<pr_number>/comments?per_page=100"
```

## Assert the check-run total

```bash
gh api --paginate "repos/<owner>/<repo>/commits/<sha>/check-runs?per_page=100" \
  | jq -s -r '"total_count=\(.[0].total_count) returned=\([.[].check_runs[]] | length)"'
```

## Gate 1: list the checks

```bash
gh pr checks <pr_number> -R <owner>/<repo> --json name,state,bucket
```

`gh pr checks` aggregates both workflow check-runs and external commit-statuses, which is why one
name can show two rows.

### Verify a duplicated check name

List every check run on the head (`<sha>` is the 40-hex head SHA) and find the duplicated name's
row in the output:

```bash
gh api --paginate "repos/<owner>/<repo>/commits/<sha>/check-runs?per_page=100" \
  --jq '.check_runs[] | [.name, .status, .conclusion] | @tsv'
```

## Gate 2: list failing checks

```bash
gh pr checks <pr_number> -R <owner>/<repo> --json name,state,bucket --jq '.[] | select(.bucket == "fail")'
```

The last-resort log eyeball is `gh run view <run-id> -R <owner>/<repo> --log-failed`, which
truncates at the CLI display layer; see [monitor.md](monitor.md#fetch-failed-logs).

## Gate 4: read the three comment surfaces

```bash
# PR reviews (review body — a reviewer that posts no issue comment lands here)
gh api --paginate "repos/<owner>/<repo>/pulls/<pr_number>/reviews?per_page=100" \
  | jq -r '.[] | "\(.user.login): \(.state) — \(.body[:100])"'

# Inline review comments (diff-level)
gh api --paginate "repos/<owner>/<repo>/pulls/<pr_number>/comments?per_page=100" \
  | jq -r '.[] | "\(.user.login): \(.body[:100])"'

# General PR comments (conversation tab)
gh api --paginate "repos/<owner>/<repo>/issues/<pr_number>/comments?per_page=100" \
  | jq -r '.[] | "\(.user.login): \(.body[:100])"'
```

## Gate 5: count inline comments on this head

One reviewer per run, with its discovered login in the `--arg login` value:

```bash
HEAD_SHA=$(git -C "<checkout>" rev-parse HEAD)
gh api --paginate "repos/<owner>/<repo>/pulls/<pr>/comments?per_page=100" \
  | jq -s --arg sha "$HEAD_SHA" --arg login "<discovered reviewer login>" \
    '[.[][] | select(.user.login == $login and .original_commit_id == $sha)] | length'
```

## Gate 5: seconds since the last activity

The newest check-run completion or commit status on the head, or review or comment on the PR,
and the seconds since it:

```bash
HEAD_SHA=$(git -C "<checkout>" rev-parse HEAD)
if stamps=$(
  gh api --paginate "repos/<owner>/<repo>/commits/$HEAD_SHA/check-runs?per_page=100" --jq '.check_runs[].completed_at // empty' &&
  gh api --paginate "repos/<owner>/<repo>/commits/$HEAD_SHA/statuses?per_page=100" --jq '.[].updated_at' &&
  gh api --paginate "repos/<owner>/<repo>/pulls/<pr_number>/reviews?per_page=100" --jq '.[].submitted_at // empty' &&
  gh api --paginate "repos/<owner>/<repo>/pulls/<pr_number>/comments?per_page=100" --jq '.[].created_at' &&
  gh api --paginate "repos/<owner>/<repo>/issues/<pr_number>/comments?per_page=100" --jq '.[].created_at'
); then
  [ -z "$stamps" ] || printf '%s\n' "$stamps" | sort | tail -n 1 |
    jq -R -r '"last_activity=\(.) seconds_since=\(now - fromdateiso8601 | floor)"'
else
  echo "last_activity=unknown"
fi
```

Each `--jq` filter maps one element at a time, so `--paginate` stays safe. This session's own
replies count as activity. The `&&` chain stops at the first `gh api` read that fails, and
`last_activity=unknown` then means the gate is unknown and counts as not met: read it again
rather than take the reads that did succeed. No output: every read succeeded and nothing has
finished or posted yet.
