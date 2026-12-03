# rollup-queue fixture

`queue.jsonl`: one pull request per line, the `statusCheckRollup` answers of 39 pull requests of this
repository, read with gh 2.106.0 on 2026-12-03 (UTC), for timing `pr_queue_snapshot` over a queue with
every GitHub read stubbed. No test reads it.

It joins three answers, one line per PR number (`jq -s -c 'add | unique_by(.number) | sort_by(-.number)[]'`):

- `gh pr list -R melodic-software/claude-code-plugins --state open --limit 25 --json number,headRefOid,isDraft,mergeStateStatus,mergeable,state,statusCheckRollup` (14 PRs)
- the same with `--state merged --limit 25` (25 PRs)
- the same with `--state closed --limit 11` (11 PRs, all also in the merged answer)

One read of 50 (`--state all --limit 50`) answered HTTP 504 first.
