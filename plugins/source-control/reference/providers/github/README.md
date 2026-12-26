# GitHub provider reference

The `source-control` skill bodies name operations (open a draft change request, read its checks,
reply on a review thread). This file is how GitHub, the one forge the plugin supports today, does
each with the `gh` CLI. Read it before a skill's first forge operation. Skill bodies stay
forge-neutral and the provider detail lives here per
[the skills and agents review rules](../../../../../docs/review/skills-and-agents.md).

This file indexes operations to commands; a skill's spoke is the authority on the full step around
each. A spoke whose steps need more than a table row has a provider file of the same name under a
directory named for its skill: [`pull-request/`](pull-request/) holds the GitHub commands, scripts
and `gh` facts behind the pull-request skill's `create.md`, `ready-for-review.md`, `monitor.md`,
`readiness.md`, `merge.md` and `review-venue.md`, and each spoke links its steps there. The worktree
skill's spokes need only the rows below. The babysit-prs and babysit-loop skills' spokes link
their commands in [`babysit-prs/`](babysit-prs/) and [`babysit-loop/`](babysit-loop/).

A pull request is GitHub's change request; this file uses its terms.

## Identity and repository

| Operation | GitHub command |
|---|---|
| The current login | `gh api user --jq .login` |
| The current repository as `owner/repo` | `gh repo view --json nameWithOwner -q .nameWithOwner` |
| The repository's default branch | `gh repo view --json defaultBranchRef -q .defaultBranchRef.name`; in a sandboxed session, `gh api "repos/{owner}/{repo}" --jq '.default_branch'` |
| Read a tracked file from a repository's default branch | `gh api repos/<owner>/<repo>/contents/<path>` (the `content` field is base64) |

### Target repository

A `gh` command given no repository does not simply use `origin`. It takes `-R` or `GH_REPO`
first, then the remote `gh repo set-default` recorded, and without either, when it cannot
prompt (an agent's shell, or any `$(...)` capture), the first remote in its own order by remote
name, where `upstream` comes before `origin`. A stock `gh repo clone` of a fork records `upstream`
as the default. So in a fork checkout a bare write can land on the upstream repository.

Each phase that writes resolves the repository once, before its first write (ready and evidence
before their first read too), with `bash "<skill-dir>/scripts/target-repo.sh" [--dir <checkout>]`
(the pull-request skill's script), reports the `target repository:` line it prints, and targets
that repository with every later read and write of the phase. Each write names it:
`-R <owner>/<repo>` on `gh pr` and `gh issue`, `repos/<owner>/<repo>/...` on `gh api`, as
[merge](pull-request/merge.md#merge-command) already does. A phase that runs shell blocks also
exports `GH_REPO` with it, which every other `gh` call follows, the scripts the phase runs
included, and which `{owner}/{repo}` placeholders expand from. `gh repo view` with no argument
ignores `GH_REPO` (gh 2.103.3), so a script that needs the repository reads
`gh api 'repos/{owner}/{repo}' --jq .full_name` instead. The script resolves in this order:

1. `GH_REPO`, when set: the caller's explicit choice, or the repository an earlier block resolved.
2. When the remotes name two or more github.com repositories, the fork among them: a remote's
   repository the caller can push to (`.permissions.push`) whose parent (`.parent.full_name`,
   both from `gh api repos/<owner>/<repo>`) is the recorded default or another remote's
   repository, `origin` checked first. A fork checkout works on the fork, even when a stock fork
   clone recorded upstream as gh's default; a contributor's fork added as a remote does not
   capture a maintainer's writes. A failed read of a repository stops the script with exit 1.
3. The recorded default.
4. The one github.com repository the remotes name.
5. With no github.com remote, gh's own resolution.

It refuses when the remotes cannot decide: two or more github.com repositories, none a fork of
another that the caller can push to, and no default recorded. It then prints the `gh repo set-default <owner>/<repo>` fix,
and the refusal stops the phase: which repository is the target is the user's choice, not the
script's. A pull request meant for upstream from a fork names its base repository explicitly
([out-of-tree create](pull-request/create.md#open-the-pr-from-an-out-of-tree-orchestrator),
triangular flow).

A phase that writes (create, ready, merge) passes `--write`: the script then also refuses, with
exit 1, a resolved repository GitHub reports you cannot push to (`.permissions.push` false), so
a clone of someone else's public repository never receives your pull request or flip. Inside GitHub Actions (`GITHUB_ACTIONS=true`) the check is skipped, since a lane acts on the repository it checked out and its token may not hold push. An absent
`permissions` field passes. Read-only callers (logs, annotations, polling) omit the flag.

- **Pointer**: [`gh repo set-default`](https://cli.github.com/manual/gh_repo_set-default),
  [`gh repo clone`](https://cli.github.com/manual/gh_repo_clone) and
  [`gh help environment`](https://cli.github.com/manual/gh_help_environment) (`GH_REPO`).
- **As of**: 2026-11-11, gh 2.103.3.
- **Recheck trigger**: a gh release note that changes how commands pick the base repository or
  what `gh repo set-default --view` prints.

## Resolve a pull request

| Operation | GitHub command |
|---|---|
| The current branch's PR number | `gh pr view --json number -q .number` |
| The same, with the branch named (ambiguous or stale checkout) | `gh pr view "$(git branch --show-current)" --json number -q .number` |
| State for the smart default | `gh pr view --json state,number,isDraft` (non-zero exit: no PR) |
| The current branch's PR with author and head branch (babysit-prs single-PR scope) | `gh pr view --json number,url,author,headRefName` |
| Number, URL and state for `status` | `gh pr view <N> --json number,url,state` |
| Head commit | `gh pr view <N> --json headRefOid -q .headRefOid` |
| Mergeability | `gh pr view <N> --json mergeable`; `CONFLICTING` means GitHub runs no workflows until the base is integrated |
| The PR for a branch | `gh pr list --head <branch> --json number,title,state` |
| Whether a branch's PR merged (worktree cleanup) | `gh pr list --state merged --head <branch>`; a non-empty result means merged |
| PRs for worktree cross-reference (one call per worktree branch, all states) | `gh pr list --head <branch> --state all --json number,title,state,headRefName`; a PR whose head is `<branch>` is a match, and a failed call marks that branch's PR lookup incomplete |
| Your own open PRs here | `gh pr list --state open --author "@me" --json number` |
| Your own open PRs across an owner | `gh search prs --state open --author @me --owner <owner> --json repository` |

`gh pr view` with no number resolves by the checked-out branch. Resolve the number once at phase
entry and pass it to every later `gh` call in that phase.

## Change the pull request

| Operation | GitHub command |
|---|---|
| Open a draft PR | `gh pr create -R <owner>/<repo> --draft` (with `--head <branch>` on the PR-only entry), never `--reviewer` |
| Check out the PR head | `gh pr checkout <N>`, or `gh pr checkout <N> --detach` when the branch is locked in another worktree. It is fork-safe: a fork's head branch is not fetchable from `origin` by name |
| Merge the base into the head | `gh api --method PUT repos/<owner>/<repo>/pulls/<N>/update-branch -f expected_head_sha=<sha>`, pinned to the decision's head (pull-request `ready-for-review.md`) |
| Flip a draft ready | `gh pr ready <N> -R <owner>/<repo>`, run only inside `/source-control:pull-request ready`, never bare |
| Merge a PR | `gh pr merge <N> -R <owner>/<repo>` with the PR number and repository written literally, plus the flags the repository needs: `--squash`, `--auto` on a merge-queue or auto-merge base, `--admin` only where a code-owner review blocks an otherwise ready merge and the consumer's policy allows it, and never on a merge-queue base, where it merges past the queue (arm `--auto --match-head-commit <sha>` instead). An immediate merge runs after `gh pr checks <N> -R <owner>/<repo> --required &&` in the same command; an `--auto` arm or queue enqueue does not. `--match-head-commit <sha>` is optional for an immediate merge and required with `--auto`. A refused merge is reported, never handed to the user or retried in another shape ([pull-request/merge.md](pull-request/merge.md#merge-command); pull-request `merge.md` §4.2.1 owns when to merge without asking). A babysit lane merges only through its merge-gate wrapper (babysit-prs `safety.md`) |
| Open a tracking issue | `gh issue create -R <owner>/<repo>` |

## Checks and CI logs

| Operation | GitHub command |
|---|---|
| List the PR's checks | `gh pr checks <N>`; never `--watch`, which blocks the foreground |
| CI logs, last resort | `gh run view --log-failed`, which truncates large logs at the CLI display layer ([cli/cli#11059](https://github.com/cli/cli/issues/11059), [#10551](https://github.com/cli/cli/issues/10551), [#7771](https://github.com/cli/cli/issues/7771)); the `fetch-logs` action's annotation and archive paths return complete data |

A workflow that exchanges an OIDC token fails when the PR modifies that workflow file: the file
must match the default branch for the exchange to succeed (the Claude GitHub App's exchange
answers "Workflow validation failed", [anthropics/claude-code-action#443](https://github.com/anthropics/claude-code-action/issues/443)).
Classify that failure as informational.

## Review surfaces

GitHub splits PR feedback across three paginated surfaces, oldest first.
Pass `--paginate` and `per_page=100` on every read, or the newest item (usually your own reply) is
missed.

| Surface | Read |
|---|---|
| Inline review-thread comments | `gh api --paginate "repos/<owner>/<repo>/pulls/<N>/comments?per_page=100"` |
| Conversation (issue-level) comments, where AI-review summaries land | `gh api --paginate "repos/<owner>/<repo>/issues/<N>/comments?per_page=100"` |
| Reviews (bodies of APPROVED, CHANGES_REQUESTED and COMMENTED reviews) | `gh api --paginate "repos/<owner>/<repo>/pulls/<N>/reviews?per_page=100"` |

Round scoping: inline comments carry `original_commit_id`, reviews carry `commit_id`, and
conversation comments carry only `created_at`.

| Operation | GitHub command |
|---|---|
| React to a comment | `POST` to the comment's `/reactions` endpoint (`+1`, `-1`, `eyes`); verify with a `GET` on the same endpoint filtered on `<posting-identity>` and the reaction's `content`. Review bodies have no reactions endpoint |
| Reply on an inline thread | `gh api repos/<owner>/<repo>/pulls/<N>/comments/<id>/replies -F body=@<body-file>` |
| Reply on the conversation | `gh pr comment <N> -R <owner>/<repo> --body-file <body-file>` |
| Verify an inline reply (D5, before any fix) | the inline surface filtered with `--jq '.[] \| select(.id == <reply-id> and .in_reply_to_id == <original-id> and .user.login == "<posting-identity>")'`, `<reply-id>` being the `id` the `replies` write returned |
| Verify a conversation reply (D5, before any fix) | the conversation surface filtered with `--jq '.[] \| select(.id == <reply-id> and .user.login == "<posting-identity>" and (.body \| contains("<!-- d5 finding="))) \| .body'`, `<reply-id>` being the `#issuecomment-<id>` suffix of the URL `gh pr comment` printed |
| Verify an inline follow-up citing the fix | the inline surface filtered with `--jq '.[] \| select(.id == <reply-id> and .in_reply_to_id == <original-id> and (.body \| contains("<sha>")) and .user.login == "<posting-identity>")'`, `<reply-id>` from the follow-up write, never `.[-1]` |
| Verify a conversation follow-up citing the fix | the conversation surface filtered with `--jq '.[] \| select(.id == <reply-id> and (.body \| contains("<sha>")) and .user.login == "<posting-identity>") \| .body'`, `<reply-id>` being the `#issuecomment-<id>` suffix of the URL the follow-up's `gh pr comment` printed, never `.[-1]` |
| Tell a bot from a person | REST `user.type == "Bot"`; GraphQL `author.__typename == "Bot"` |
| Resolve a review thread | the GraphQL `resolveReviewThread` mutation, then confirm `isResolved == true` over GraphQL |

Write a reply body to a file with the Write tool and pass the file: a reply often quotes reviewer
text, and a quote, `$(…)` or backtick inside it can break out of an inline shell argument.

## Branch rules

| Operation | GitHub command |
|---|---|
| Effective rules on a branch | `gh api repos/<owner>/<repo>/rules/branches/<branch>` |
| Classic protection fallback | `gh api repos/<owner>/<repo>/branches/<branch>/protection` |
| Whether head branches are deleted on merge | the repository's `delete_branch_on_merge` field: `gh api repos/{owner}/{repo} --jq '.delete_branch_on_merge'` |

## Sandboxed sessions: GraphQL is unavailable

In a cloud session behind the GitHub proxy, this plugin treats GraphQL as unavailable: when a
GraphQL call is refused there, take the REST route the spoke names and leave the token as it is:
the refusal comes from the proxy, not from the token or its scopes. `gh pr view --json`, `gh repo view --json`, `gh pr create`, `gh pr ready` and
`gh pr merge` all run over GraphQL.

- **Pointer**: when you need what the proxy refuses and how its refusal reads, fetch
  [Configure cloud environments: GitHub proxy](https://code.claude.com/docs/en/cloud-environments#github-proxy)
  live.

Probe read-only:

```bash
gh api graphql -f query='query{viewer{login}}' --jq '.data.viewer.login'
```

A login means GraphQL is served. Under the restriction, the babysit engine re-sources the
`gh pr view` bundle over REST (`GET …/pulls/{n}` plus the commit check-runs and combined-status
endpoints), so discovery, classification, branch-rule and freshness checks keep working.
Review-thread resolution has no REST equivalent and is not approximated: the merge gate reports
`threadResolutionProven: false` and `unresolvedThreadCount: null` and holds the PR as readiness
UNPROVEN. `reviewDecision` degrades the same way, because REST can prove `CHANGES_REQUESTED` but
not an approval (GitHub folds CODEOWNERS and the required-reviewer count into that field). The same
restriction is handled in the pull-request skill's `create.md` §2.4.0 and the
[work-item-tracker GitHub adapter](../../../../work-items/tools/work-item-tracker/adapters/github/README.md).

## Draft stage

Mark a draft ready before any merge attempt on it.

- **Pointer**: when you need what the draft stage blocks, fetch
  [Marking a pull request as ready for review](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/proposing-changes-to-your-work-with-pull-requests/changing-the-stage-of-a-pull-request#marking-a-pull-request-as-ready-for-review)
  live.

## API budget

Every `gh` call by every agent and session under one user shares that user's hourly budget: 5,000
REST requests and 5,000 GraphQL points. `gh` never retries or backs off. Every unattended loop
follows this cadence:

- **Which bucket.** GraphQL: `gh pr view`, `gh pr list`, `gh pr checks` (`--watch` re-queries every
  10 s), `gh pr create`, `edit`, `ready` and `merge`, `gh issue`, `gh api graphql`. REST: `gh run`,
  `gh api <path>`.
- **Waiting.** In the background, on events: the pull-request monitor's `monitor-poll.sh`, the
  pull-request skill's `ready-wait.sh`, or `gh event listen` on the pull request with the one
  event set `GH_PR_EVENT_TYPES` in `lib/gh.sh` names, reading the state once the stream attaches
  and after each event ([pull-request/monitor.md](pull-request/monitor.md#poll-checks-over-rest)).
  A session waiting on several PRs of one repository runs one watch over all of them, since
  `monitor-poll.sh` takes several `--pr` values. Poll only where Event Streams is unavailable, at
  90 s or longer: `monitor-poll.sh --until-settled --no-events` for a pull request (zero ANSI
  redraws, conditional REST `304` reads), or for a single non-PR workflow run
  `gh run watch <id> --compact --exit-status -i 90 >/dev/null` followed by
  `gh run view <id> --json conclusion,jobs` (unredirected `gh run watch` reprints the full job tree
  with ANSI escape codes on every tick; the default interval is 3 s),
  or REST reads of `repos/<owner>/<repo>/pulls/<n>` and `commits/<sha>/check-runs`. The one
  exception is a wait of two minutes or less that no event can end, such as `ready-wait.sh`'s
  waits around the ready flip for a CI run to register: it reads every 10 s over REST, where an
  unchanged answer is a `304` that costs nothing, rather than looping `gh pr view` or running `gh pr checks --watch`. 90 s is a floor per watcher, not a budget: with several
  watchers, poll every 2 s × watchers × counted requests per poll or slower, which keeps them near
  a third of the hourly REST budget. A `304 Not Modified` answer to a conditional request is not
  counted, so the pull-request monitor's seven reads count only when their answer changed; its three
  check reads are conditional only through `lib/gh-reads.sh` (outside CI, on bash 4 or later), so in
  CI or on bash 3 they count on every poll, three or more each. Measured
  on 2026-11-23: none on an idle poll, and two, three and four (an average of three) on polls while
  CI ran; the worst case is seven, every read changed, plus one request per extra page, and a push
  alone changes at least four (the PR, and the runs, check runs and status of the new head). Ten
  monitors at the average fit the 90 s default (about 1,200 counted requests an hour); ten at the
  worst case at once would count about 2,800 an hour, so pass a larger `--interval` when many
  watched PRs are pushed together.
- **GraphQL-only fields** (`isInMergeQueue`, `mergeQueueEntry`, `reviewThreads`, `statusCheckRollup`):
  query with `gh api graphql` once at the point you decide (never `gh pr view --json isInMergeQueue`,
  which `gh` rejects because `isInMergeQueue` is not a `gh pr view --json` field).
- **Writes.** One at a time, at least 1 s apart, never in a retry loop. Secondary limits cap
  content-creating requests at 80 a minute and 500 an hour, and all requests at 100 concurrent.
- **Rate-limit errors.** Stop at the first one; never retry in a loop or probe for recovery. Wait
  until `x-ratelimit-reset`, or `retry-after` when a secondary limit sends it, else at least one
  minute, then back off exponentially and give up after a few tries. `gh api rate_limit` does not
  show secondary limits and can count against them.
- **Event subscriptions.** When `gh event listen` fails with "request rejected, or the subscription
  limit may have been reached", or `monitor-poll.sh` or `ready-wait.sh` prints an `EVENTS-LIMIT`
  line, delete the event subscriptions of merged and closed PRs
  ([Delete the event subscriptions of merged and closed PRs](pull-request/merge.md#delete-the-event-subscriptions-of-merged-and-closed-prs)),
  then retry the listen once (both `monitor-poll.sh` and `ready-wait.sh` prune terminal-PR
  subscriptions automatically via `terminal-pr-subscriptions.sh` and retry once before printing
  `EVENTS-LIMIT` and falling back to timer reads). When it fails that way again, wait without events
  as **Waiting** says and report that the wait polls.

Pointer: [best practices for using the REST API](https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api),
[REST rate limits](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api),
[GraphQL rate limits](https://docs.github.com/en/graphql/overview/rate-limits-and-query-limits-for-the-graphql-api).
As-of: 2026-11-23. Recheck trigger: either rate-limits page changes a figure, the best-practices
page changes what a 304 counts against, or a `gh` release changes the `run watch` or
`pr checks --watch` interval or adds retries.
