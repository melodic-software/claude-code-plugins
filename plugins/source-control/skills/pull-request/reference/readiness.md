# PR Merge Readiness Checklist

Single source of truth for merge readiness. Both [monitor-loop-and-fixes.md](monitor-loop-and-fixes.md) (Phase 3.4) and [merge.md](merge.md) (Phase 4.1) reference this file. **Every item must be satisfied before suggesting merge. No exceptions, regardless of PR type or `full` mode.**

Ownership: the mechanical conditions (hold labels, unresolved review threads, changes-requested reviews, failed and pending checks, the pr-verify verdict) are decided by `scripts/merge-readiness.sh`, the script the guardrails merge guard also runs, which [merge.md](merge.md) §4.1 step 3 runs at the pinned head. The gates below own judgment and process: investigating failures, security triage, comments, the cooldown and reviewer waits. GitHub rulesets are the server-side backstop.

## Expected PR actors

Monitor must discover and track every PR actor. Actors fall into three categories by how they report:

### Actor categories

| Category | How they report | How to discover | Timing |
|----------|----------------|-----------------|--------|
| **Check-run actors** | Status/conclusion fields on the PR's checks list | Poll with the [monitor-auto-watch.md](monitor-auto-watch.md) §3.0.1 REST read until all reach terminal state (the checks list is a one-off read only; [GitHub](../../../reference/providers/github/pull-request/readiness.md#discover-actors)) | Deterministic: GitHub triggers them on push |
| **Check-run + comment actors** | Both a check run and a PR comment | Poll checks and comments | Check run arrives first, comment follows |
| **Comment-only actors** | PR comments only, no check run | Poll the PR's conversation comments, paginated ([GitHub](../../../reference/providers/github/pull-request/readiness.md#discover-actors)) | Non-deterministic: arrives at an unpredictable time |

### Discovery (not hardcoded)

**Discover active actors on each monitoring cycle** rather than assuming a fixed list:

1. **Check runs**: the PR's checks list, read with name, state and bucket ([GitHub](../../../reference/providers/github/pull-request/readiness.md#discover-actors)), shows all check runs and commit statuses. Every entry here must reach terminal state and be classified
2. **Comments**: the PR's conversation comments, read paginated ([GitHub](../../../reference/providers/github/pull-request/readiness.md#discover-actors)), list them. Every comment from a `[bot]` account is a PR actor needing evaluation. Unpaginated, a bot that commented early on a busy PR is absent from the actor list
3. **Security scans**: any check run containing "security", "guardian", "CodeQL", "Snyk", "Dependabot", or similar in the name is a security actor. These get mandatory triage (see Gate 3)

**Required vs soft heuristic:**

- Check runs showing `FAILURE` → **required**: must be investigated and classified before merge
- Check runs showing `SUCCESS` or `SKIPPED` → **pass**: no action needed
- Security-related check runs (any state) → **required**: must evaluate findings even on SUCCESS (confirm no suppressions are hiding issues)
- Comment-only bot comments → **soft**: evaluate if posted, but don't block forever waiting. Apply cooldown period (Gate 5) to give them time to arrive
- CI gateway check (whatever it's named) → **required**: must pass

### Common actors (reference shapes)

Reference shapes only: the discovery logic above is authoritative, and the consuming repo's workflow set defines the real actor list.

| Actor | Reports as | Notes |
|-------|-----------|-------|
| CI workflows | Check runs (names vary by ecosystem) | Repos often aggregate into a single required gateway check |
| AI reviewers | Check run, PR review, or both, varying by reviewer | Where a reviewer's round lands, which push its comments belong to, and how long it takes are per-reviewer facts. Look the discovered login up in [reviewer-shapes.md](reviewer-shapes.md); a reviewer with no record there gets the Gate 5 cooldown and no reviewer-specific wait |
| Security scanners (GitGuardian, Snyk, CodeQL, …) | Check run + comment | Mandatory triage per Gate 3 when present |

### When actors change

When a security scanner or reviewer is added, replaced, or removed:

1. Discovery logic handles it automatically: new check runs appear in the checks list, new bot comments appear in the comments API
2. If a new actor is comment-only and critical, consider converting it to a required status check via a GitHub Action

## Reading GitHub list APIs

Every gate below reads a GitHub list endpoint; each returns **one default-sized page** unless asked for more and reports nothing when it truncates, so a truncated read is a confidently wrong answer, not a visibly short one.

- **Pointer**: when the default page size matters, fetch [Using pagination in the REST API, About pagination](https://docs.github.com/en/rest/using-the-rest-api/using-pagination-in-the-rest-api#about-pagination) live.

Three rules, all absolute:

**1. Paginate every list read.** `--paginate` with `per_page=100`. Without it, "is X present?" answers a silent *no* for anything on an unfetched page: on a PR head with more check runs than one page holds, a reader concludes a required context never attached when it attached and was green.

**2. Select list records by property rather than positional index.** `.[-1]` on a truncated list is the last item of the first page, not the newest: a real, plausible, wrong record. Select by the property you care about (an id, a SHA, an author, a timestamp) so the wrong record cannot satisfy the query. **Where the query is a control gate you will act on, such as "did my write land?", one property is usually not enough.** Constrain whatever else could satisfy the selector: a SHA in a comment body proves the SHA was mentioned, not that *you* posted it, so a reviewer quoting it passes the gate while your failed write goes unnoticed. Pin the identity as well.

**3. Reduce across pages with `jq -s` rather than inside `--jq`.** With `--paginate`, `gh` applies `--jq` to **each page separately**, so anything that folds a whole list (`length`, `sort_by`, `add`, `max`, `group_by`) silently answers per page: a count over four pages prints four numbers, none the total; a `sort_by` emits four separately-sorted arrays. Element-wise filters (`.[] | select(f)`, `.[] | f`) are safe because their results concatenate; bare `map(f)` builds an array per page, so use `map(f) | .[]` or `.[] | f`. When the operation folds, drop `--jq` and slurp the page stream with `jq -s`, indexing pages with `.[][]`.

Pagination alone only moves the cliff from the default page size to 100, so where an endpoint reports a total, assert against it, slurping per rule 3: read the commit's check runs and print the endpoint's `total_count` beside the number of runs returned ([GitHub](../../../reference/providers/github/pull-request/readiness.md#assert-the-check-run-total)).

The two numbers must be equal; when they are not, re-fetch before drawing any conclusion from the response. The comments and reviews endpoints report no total, so rule 1 plus a property-based selector is the whole discipline there.

## The readiness checklist

Run this checklist **twice**: once when monitor declares convergence (3.4), and again immediately before merge execution (4.1). The second catches comments or status changes that arrive between monitor completion and merge.

### Gate 1: All check runs in terminal state

List the PR's checks with name, state and bucket ([GitHub](../../../reference/providers/github/pull-request/readiness.md#gate-1-list-the-checks)).

- [ ] Every check run is in a terminal state (`SUCCESS`, `FAILURE`, `SKIPPED`), none `PENDING` or `IN_PROGRESS`
- [ ] No unexpected checks missing (compare against expected actors table)

**Gotcha: one name may show duplicate entries (`SUCCESS` check-run + stuck `PENDING` commit-status).** The checks list aggregates both workflow check-runs and external commit-statuses, so a workflow and an external app posting under one name produce two rows: the workflow's check-run resolves cleanly, while the app's redundant commit status may sit at `PENDING` indefinitely. When you see two rows for one name, one `pass|SUCCESS` with a `link` and one `pending|PENDING` with no link, treat the check-run as authoritative. Verify by listing every check run on the head with its name, status and conclusion, and finding the duplicated name's row in the output; the name never goes into the query ([GitHub](../../../reference/providers/github/pull-request/readiness.md#verify-a-duplicated-check-name)).

Match the name by reading the output, never by typing it into the command: a check name is chosen by whoever wrote the workflow (a fork PR names its own jobs), so inside a shell argument or a jq program it can run shell code or act as a regex. If its row reads `completed success`, the stuck commit-status is the redundant external bot. Classify it as non-blocking, document, and proceed. `mergeStateStatus=UNSTABLE` will reflect the stuck status but does not block merge when the repo's required checks are green on GitHub's side. The merge phase still merges or enqueues only on `CLEAN` ([merge.md](merge.md) §4.2), so a PR held at `UNSTABLE` by such a status goes to the user.

Pagination and the completeness assertion are required: see [Reading GitHub list APIs](#reading-github-list-apis).

### Gate 2: All failures evaluated

For every check run with `bucket == "fail"`, listed from the PR's checks ([GitHub](../../../reference/providers/github/pull-request/readiness.md#gate-2-list-failing-checks)):

- [ ] Each failure has been **investigated**: logs read via the monitor §3.1 tiered fetch chain (bundled `fetch-annotations.sh` → `fetch-failed-logs.sh` full untruncated ZIP; the CLI's failed-log view only as a last-resort eyeball, since it truncates at the CLI display layer; [GitHub](../../../reference/providers/github/pull-request/readiness.md#gate-2-list-failing-checks))
- [ ] Each failure is **dispositioned**: fixed and re-run until it passes, or, when the check gates nothing for this repository, named in the guardrails `merge_guard_ignored_checks` setting by the person who owns that setting. No failure is judged informational here: the readiness script and the merge guard block every failed check the setting does not name, except one their workflow-file exemption passes ([monitor-loop-and-fixes.md](monitor-loop-and-fixes.md) §3.1, `Workflow validation failed`)
- [ ] A check that setting names is listed in the monitoring report with its exact error message
- [ ] A review lane that failed on a usage or rate limit is ABSENT: it reviewed nothing, so Gate 5's lane-substitution item applies to it
- [ ] **No undispositioned failures**: every `FAILURE` state must be fixed, named in the setting, or passed by that exemption

### Gate 3: Security scans evaluated

Identify all security-related actors (check runs with "security", "guardian", "CodeQL", "Snyk", "Dependabot", etc. in the name, plus any `[bot]` comments about secrets/vulnerabilities).

- [ ] Every security actor's check run status checked
- [ ] If a security actor posted a comment: **read full comment**, identify each finding
- [ ] Each finding classified: **true positive** (BLOCK: fix or remove the secret/vulnerability), **false positive** (document why, e.g., "code examples in course-digest, not actual secrets"), or **not applicable**
- [ ] True positives resolved before merge, no exceptions
- [ ] False positives documented in monitoring report (rationale for dismissal)
- [ ] Findings dismissed in scanning tool's UI/dashboard as appropriate (e.g., "Skip: false positive" for GitGuardian, "Dismiss alert" for CodeQL/Dependabot)

### Gate 4: All comments processed

Read all three comment surfaces, paginated, printing each item's author and the start of its body ([GitHub](../../../reference/providers/github/pull-request/readiness.md#gate-4-read-the-three-comment-surfaces)): the PR reviews (review body, with its state; a reviewer that posts no issue comment lands here), the inline review comments (diff-level), and the general PR comments (conversation tab).

- [ ] Every substantive comment from every reviewer (bot or human) has been:
  - Read and understood
  - Classified per [monitor-loop-and-fixes.md](monitor-loop-and-fixes.md) §3.3 (VALID fix now / VALID defer / INCORRECT / UNCERTAIN)
  - Reacted to (thumbs up/down for bots, user approval for humans)
  - Replied to with evidence
- [ ] No unprocessed comments exist
- [ ] Every discovered comment-only actor waited for on the terms Gate 5 sets for it

### Gate 5: Cooldown period

- [ ] **Minimum 2 minutes** have elapsed since last check-run completion or comment arrival, read as `seconds_since` from GitHub's timestamps ([GitHub](../../../reference/providers/github/pull-request/readiness.md#gate-5-seconds-since-the-last-activity)), never estimated
- [ ] Prevents race condition where an actor hasn't posted yet but will shortly
- [ ] If a new comment or check result arrives during cooldown, **restart cooldown**
- [ ] **Per-reviewer wait:** take the reviewer logins discovery produced, the `[bot]` authors across the three comment surfaces and the reviewers on the reviews endpoint, and look each one up in [reviewer-shapes.md](reviewer-shapes.md). A login with a recorded shape is waited for on that record's terms, which distinguish a round that finished with findings, a round that finished with none, and a round that never started. A login with no record, or whose signal that file records as not observed, gets the cooldown above and nothing further: never hold the gate open for a signal no record says arrives, and never treat a check-run `pass` as "no comments coming" unless that reviewer's record says its check run is posted after its comments
- [ ] **A reviewer that posted nothing has not passed the gate, and the wait for it is bounded.** Silence can mean a round that never started or one with no findings; the reviewer's own record tells them apart, not the clock. End the wait for a reviewer on the first of three events: its record's no-findings signal appears; findings appear from it on **any** of the three surfaces, not inline comments alone, since a reviewer that posts its findings only in a review body would otherwise read as still working forever; or the wait passes the bound below. Only then does the gate move on
- [ ] **The bound is the reviewer's recorded round latency plus the cooldown above, and at least five minutes.** Past it, stop holding the gate: name that reviewer in the readiness verdict as not yet responded, say which of its artifacts are missing, and let the human weigh the missing review against merging. A reviewer with no recorded latency gets the same five-minute floor. Reaching the bound is a reported outcome, never a silent pass and never a reason to keep re-firing the trigger phrase in a loop
- [ ] **Scope the wait to the current push.** Comments from an earlier round are not evidence that this round finished, and each surface carries a different field for "which commit was this written against". Inline review comments (`pulls/<pr>/comments`) carry both `original_commit_id` and `commit_id`; select on `original_commit_id`. The reviews endpoint (`pulls/<pr>/reviews`) carries `commit_id` alone, frozen at the reviewed commit. Issue-level comments (`issues/<pr>/comments`) carry no commit field at all, so scope those by `created_at` against the push time. For the inline surface, count one discovered reviewer's comments whose `original_commit_id` is the current HEAD SHA, one reviewer per run ([GitHub](../../../reference/providers/github/pull-request/readiness.md#gate-5-count-inline-comments-on-this-head)).

  `commit_id` is the wrong field for this question: it re-anchors to the newest head while a comment's hunk still applies, so it counts surviving prior-round comments as current and short-circuits the wait. Unpaginated, the count also undercounts: the comments you wait on are the newest, exactly what page 1 omits on a PR with prior rounds. Slurp the count rather than passing it to `--jq`, per rule 3.

<!-- contract-restatement-begin: B2-lane-productivity -->
- [ ] **A review lane that produced nothing for this round is substituted before the gate clears, not merely reported.** Take the roster for this item from the checks roster (the PR's checks list), not from the bot authors the reviewer roster above is built from: a lane that posted nothing is missing from every author-derived roster by construction, so that roster would apply this item to an empty set, which is exactly the lane this item exists for. Its own check row cannot settle it either: these lanes report on their session rather than on their output, so a session that ends without error is green whether or not it reviewed anything, and cost is no signal since the session is billed either way. Judge the lane by the artifacts the scoping rule above attributes to this head, bounding a rerun of the same head by timestamp against the run's start, since a rerun's artifacts carry the same SHA; zero attributed artifacts means nothing was reviewed, however green the row, with one exception: when this head is a base merge that passes the fully-empty `git show --remerge-diff` test in B2 of [monitor.md](monitor.md)'s per-iteration checklist, which owns the test, the latest productive review on the pre-merge head counts for this head, and the lane needs no substitute. When that test prints anything or cannot be computed, zero attributed artifacts still means nothing was reviewed. Then run a local review over the same diff (`/review:fanout` for breadth, or the bundled `/code-review` against an explicit target for a correctness lane, whichever resolves in this session), then name every absent lane and its substitute on the verdict's `Review lanes:` line. A lane whose posted body admits it fell back to a manual pass counts as absent on the same terms. This is what the bound above hands off to: reaching the bound ends the wait, it does not supply the review.
<!-- contract-restatement-end: B2-lane-productivity -->

### Gate 6: No pending work

- [ ] No fix pushes are in flight (a push restarts the entire monitoring loop)
- [ ] No VALID (fix now) comments remain unaddressed
- [ ] No UNCERTAIN classifications remain unresolved (escalate to user)
- [ ] Where the repository runs pr-verify, no `fail` verdict at the head without a later pass ([monitor.md](monitor.md) B3); its notes are review threads, settled under Gate 7

### Gate 7: No unresolved review threads

An unresolved review thread can hold the merge while every check is green, and Gates 1 to 6 read nothing that shows it. Read the threads with the bundled gate, which counts them exactly as the `/source-control:babysit-prs` merge gate does, outdated ones included. `fetch_review_threads` in `skills/babysit-prs/scripts/babysit_gh_reviews.py` owns how threads are fetched and why a failed fetch reports unproven instead of zero. `<owner>/<repo>` is the repository resolved from `<checkout>`, never from the shell's directory; on a triangular flow, the PR's base repository, named explicitly ([GitHub](../../../reference/providers/github/pull-request/readiness.md)):

```bash
bash "<scripts-dir>/source-control-review-threads" <owner>/<repo>#<pr_number>
```

This gate lists the threads to settle while monitoring. At merge, the readiness script in [merge.md](merge.md) §4.1 step 3 reads them again, every page, falling back to the Claude Code cloud route where GraphQL is refused, and its verdict decides.

- [ ] The first line reads `THREADS_OK unresolved=0`
- [ ] On `THREADS_BLOCKED`, name every listed thread (path, first commenter, URL) in the verdict as a blocker. Settle each through D7.5 in [monitor.md](monitor.md)'s per-iteration checklist: resolve a bot thread whose findings all carry a disposition; a human-opened thread, or one with an open finding, is the user's to close, so lead the verdict with it
- [ ] `THREADS_UNPROVEN`, or exit 3 (no Python 3.11+ on PATH), is a held gate, never a pass: a read that did not happen is not evidence of zero threads. Report the reason and the PR's conversation tab as the place to check

## Readiness verdict

Only when all gates pass, present:

```markdown
## PR Ready for Merge

**PR:** #N: title
**Check runs:** X passed, Y skipped, Z named in merge_guard_ignored_checks
**Readiness script:** READY at <head sha> [each NOTICE line]
**pr-verify:** [the `--verdict` line at the head: pass, pass-notes, none, or off]
**Security:** GitGuardian [evaluated, N findings: X false positive, Y not applicable]
**Comments:** X from N reviewers: Y fixed, Z deferred, W incorrect
**Review threads:** 0 unresolved
**Cooldown:** 2+ min since last activity
**Reviewers:** [each discovered reviewer: responded, no-findings signal, or not yet responded at the bound with its missing artifacts named]
**Review lanes:** [each lane on the checks roster: productive, or ABSENT with what was run locally in its place]
**Failures dispositioned:**
- [each failure: fixed and passing on a re-run, or named in merge_guard_ignored_checks; a review lane that failed on a usage limit is also ABSENT on `Review lanes:`, with its local substitute named there]

**All readiness gates passed. Recommend merge.**
```

If any gate fails, present which gates failed and what action is needed, leading with any action that needs the user (a decision, an approval, a human reviewer's thread). **Never suggest merge with open gates.**

## `full` mode behavior

In `full` mode, readiness gates are not relaxed: the only difference is that monitor moves on to Phase 4 **when all gates pass**, where [merge.md](merge.md) 4.1 step 5 still asks before merging outside §4.2.1. If any gate fails, `full` mode pauses and reports; it never skips gates.

## Recap

The five failures the gates above exist to prevent:

1. **Merging with FAILURE check runs.** Never suggest merge while any check shows FAILURE that has not passed on a re-run, been named in `merge_guard_ignored_checks`, or been passed by the workflow-file exemption (Gate 2)
2. **Ignoring security scan results.** A security actor's check run and comment are both evaluated before merge (Gate 3)
3. **Not waiting for comment-only actors.** A review bot can post minutes after PR creation; the cooldown gives it time (Gate 5)
4. **Treating "no comments" as "ready".** An empty comment list may mean reviewers have not posted yet (Gate 5)
5. **Reporting "blocked" without the reason.** A merge held only by unresolved review threads shows every check green; name the threads (Gate 7)
