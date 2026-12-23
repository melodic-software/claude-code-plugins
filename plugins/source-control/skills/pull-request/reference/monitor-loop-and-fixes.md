# Phase 3: Monitor (loop, CI fixes, comments, and report)

Companion spoke to [monitor.md](monitor.md) (checklists, §3.0) and [monitor-auto-watch.md](monitor-auto-watch.md) (§3.0.0–3.0.1).

## Contents

- [3.0.5 Loop-aware monitoring (self-termination support)](#305-loop-aware-monitoring-self-termination-support)
- [3.0.6 Multi-PR scan (after readiness-pass, merge, or close)](#306-multi-pr-scan-after-readiness-pass-merge-or-close)
- [3.1 Monitoring loop (per-push)](#31-monitoring-loop-per-push)
- [3.1.5 Security scan evaluation (mandatory)](#315-security-scan-evaluation-mandatory)
- [3.2 CI failure resolution (evidence-backed)](#32-ci-failure-resolution-evidence-backed)
- [3.3 PR comment evaluation (workflow-gated)](#33-pr-comment-evaluation-workflow-gated)
- [3.4 Final monitoring report (readiness-gated)](#34-final-monitoring-report-readiness-gated)
- [3.5 Monitor integration](#35-monitor-integration)

## 3.0.5 Loop-aware monitoring (self-termination support)

When `/source-control:pull-request monitor` runs in a loop (auto-created by 3.0.1 or user-created via `/loop`), each iteration is lightweight and self-terminating. Runs **after** 3.0.1 on every iteration.

**Terminal state pre-check (mandatory first action on every iteration):** read the PR's state ([GitHub](../../../reference/providers/github/pull-request/monitor.md#read-pr-state)).

| State | Action |
|-------|--------|
| `OPEN` | Proceed to 3.1 monitoring loop as normal |
| `MERGED` | Output final report (see below), self-terminate the loop |
| `CLOSED` | Output final report (see below), self-terminate the loop |

**Readiness-pass check (OPEN PRs only):** if the previous iteration already presented "All readiness gates passed. Recommend merge." and nothing new has happened since (no check-run completions, comments, or pushes), self-terminate the loop with the protocol below; further polling adds nothing the user needs to merge. After a later push, the next `/source-control:pull-request monitor` invocation re-creates the loop via 3.0.1.

**Self-termination protocol** (when PR is MERGED or CLOSED):

1. Output a brief completion message:

   ```text
   PR #N: MERGED. Monitoring complete. Stopping watch.
   ```

2. Take the task id this session recorded when it armed the watch for this PR (§3.0.1 step 4), not a `TaskList` lookup
3. If this session holds a live watch for the PR, call `TaskStop <task_id>` to kill the background watch process, and do not re-arm it at the deadline notice
4. If it holds none (manual invocation, or the watch already exited, stopped, or reached its deadline): skip steps 2-3 and continue to step 5
5. In a cloud session that subscribed to this PR's activity (§3.0.0), unsubscribe

**Minimal output for no-change iterations.** When the Monitor watch emits nothing and there are no new CI state changes or comments since the last check, output a single status line:

```text
PR #N monitoring: OPEN | CI: 3/8 complete | Comments: 0 new | Next check in ~2m
```

This keeps context cost to ~50 tokens per iteration instead of a full report.

## 3.0.6 Multi-PR scan (after readiness-pass, merge, or close)

When current-PR monitoring ends (readiness gates pass, PR merged, or PR closed), first delete the event subscriptions of every merged or closed PR on the account, one literal delete command per subscription ([GitHub](../../../reference/providers/github/pull-request/merge.md#delete-the-event-subscriptions-of-merged-and-closed-prs)). After [merge.md](merge.md) 4.5 already did this, no subscription is left to list.

Then scan for other open PRs needing attention before going idle: list the open PRs with number, head branch, title and `statusCheckRollup` ([GitHub](../../../reference/providers/github/pull-request/monitor.md#list-other-open-prs)).

For each open PR found, report a one-line status:

```text
Other open PRs:
  #101 feat/add-auth: 2 failing checks, 1 unresolved comment
  #103 fix/null-check: all checks green, awaiting review
```

**`statusCheckRollup` pitfall: a running check has `conclusion: ""` (empty string), not `null`.**
The obvious "did anything fail" filter, `select(.conclusion != null and .conclusion != "SUCCESS")`,
therefore matches every **in-progress** check and reports running CI as failures. Select the values
you mean, never the complement:

```bash
# failures only
--jq '[.statusCheckRollup[] | select(.conclusion=="FAILURE" or .conclusion=="TIMED_OUT" or .conclusion=="CANCELLED")]'
# still running
--jq '[.statusCheckRollup[] | select(.status!="COMPLETED")]'
```

**Constraint: monitoring another PR belongs to the session that owns its branch** (§3.5), since its fixes push to that branch; this scan only reports. Report status and suggest: *"Switch to the worktree for `<branch>` to monitor PR #N."*

**When no other open PRs found:** report `No other open PRs need attention.` and let the session idle.

**Monitor does the work; it does not report and wait.** Evaluate comments (explore, research, classify), react, reply, fix VALID findings, and push. Every push in this phase is `bash "<skill-dir>/scripts/push-branch.sh" --pr <pr_number>` (plus `--dir <checkout>` for a fork head in a lane, and `--no-sync-stale-base` when [the update sequence](ready-for-review.md#decide-and-carry-out-the-update) calls for it), never a bare `git push`, so a lane's push goes through `lane-push.sh` ([ready-for-review-publish.md](ready-for-review-publish.md) 2.5.4). Pause for user input only at explicit decision gates: a CI fix with multiple viable approaches, a human reviewer's comment (§3.3.1 step 4), and merge confirmation. Do not ask whether to start evaluating; the invocation answered that. Run the full 3.1-3.4 workflow on every iteration with state changes.

## 3.1 Monitoring loop (per-push)

**PR number**: resolve once at phase entry from the checked-out branch, naming the branch explicitly if multiple PRs are open against this checkout ([GitHub](../../../reference/providers/github/README.md#resolve-a-pull-request)). Capture it in a shell var and pass it explicitly to every later checks or PR read in this phase.

After each push, run this loop until convergence (**every** check in a terminal state + all comments addressed):

1. **Mergeable pre-check (mandatory before polling):** read the PR's `mergeable` and `mergeStateStatus` first ([GitHub](../../../reference/providers/github/pull-request/monitor.md#read-mergeability)). If `mergeable == "CONFLICTING"`, GitHub will not trigger workflows: run the stale-branch recovery in §3.2. When its decision updates the branch, resolve conflicts, push, and restart the loop; when it leaves the branch alone, report that no CI runs on this head. Proceed to CI polling only when `mergeable == "MERGEABLE"`. **Never blame the platform for missing CI runs before checking this.**
2. **Poll CI:** wait on the §3.0.1 Monitor watch, or in a cloud session on the §3.0.0 background poll, and act when it emits. Never wait in a foreground `sleep` or `until` loop. The CLI's checks list is for a one-off read only, never a loop ("Polling CI from more than one worker" below). Never a blocking checks watch; before the first wait, report each pending job as queued or running per "Waiting on a pending check" below. **Wait for all checks to reach a terminal state** (pass/fail/skipped) before suggesting merge, no exceptions, regardless of PR type. Never merge while any check is pending or in_progress. **Before waiting on review lanes for a push that merged the default branch,** apply the remerge-diff test in B2 of the per-iteration checklist in [monitor.md](monitor.md), which passes only on fully empty output: when it passes, the latest productive review on the pre-merge head stands and no local substitute review is needed, but the terminal-state wait above still applies to every check, the re-run lane checks included; when it fails or cannot be computed, wait and substitute as usual
3. **Check for new comments:** on each poll, also fetch new review comments (the inline review-comment surface, paginated; [GitHub](../../../reference/providers/github/README.md#review-surfaces))
4. **Process comments immediately:** if a bot comments while CI is running, start evaluating/researching it now
5. **On CI failure:** route to 3.2 (research-driven fix)
6. **On new comment:** route to 3.3 (evaluate + respond)
7. **After any fix push:** restart the loop (new push = new monitoring cycle)

**One fix round per head, including a delegated one.** Evaluating findings as they arrive (steps 4 and 6) is not dispatching a fix for each. When a worker does the fixing, hold the brief until every check and every reviewer on the current head is terminal (§3.3.2 step 0), then send one brief with all the head's findings: each failing check with its log excerpt, each unresolved review thread, and any independent verifier's failed criteria. A brief sent while a check or reviewer is pending leaves the late finding for a second round and push, each paying again for context and a full CI run. Repeat only when the new head produces new findings.

### Polling CI from more than one worker

When more than one worker polls CI under the same token (parallel PR monitors, babysit-prs workers,
one session watching several PRs), read the PR and its checks over REST instead of the CLI's
GraphQL-backed checks list (a blocking watch included) or PR view. The §3.0.1 poll script,
`monitor-poll.sh`, is that REST read, and the read lives only in the script. For a one-off read,
run it once through Bash with `--snapshot <file>` set to a path in the scratch directory, then
read the lines after the file's marker line
([GitHub](../../../reference/providers/github/pull-request/monitor.md#poll-checks-over-rest)).
Each line is `name: bucket` for a finished check, with the same rows and
`pass|fail|skipping|cancel` buckets the CLI's checks list reports; a pending check gets no line.
The read always covers commit statuses, which the check-runs endpoint omits. The Monitor watch always uses this read, and a session waiting on several PRs arms one watch over all of them (§3.0.1). A
one-off read in a single session may keep the CLI's checks list, but a wait never uses a blocking
watch (see "Waiting on a pending check" below).

Why: the CLI's checks list and PR view query GraphQL, and concurrent workers under one token have
hit GraphQL secondary rate limits. GraphQL and REST have separate rate budgets, so REST polling
leaves the GraphQL budget for calls with no REST equivalent, such as review-thread resolution; the
concurrent-request ceiling is shared, so REST polling does not raise it. The figures, their sources and the recheck trigger are in the
[GitHub provider reference](../../../reference/providers/github/pull-request/monitor.md#why-polling-uses-rest).

### Waiting on a pending check

Any wait longer than one read is a REST poll on a fixed schedule, never the CLI's blocking checks
watch, whatever the worker count. That watch re-runs its GraphQL query on a short fixed interval
until every check settles
([GitHub](../../../reference/providers/github/pull-request/monitor.md#wait-on-a-pending-check)), so its cost grows with the wait's length, not with how much
changes; one session watching a job in a saturated self-hosted queue exhausted the account's
GraphQL limit before the job started. Poll with the §3.0.1 REST read at the monitor cadence: 90s in
the Monitor watch and in the cloud background poll (§3.0.0), and never faster while every
pending check is queued.

Before the first wait, split `pending` into **queued** and **running**, which the bucket cannot
tell apart: every status short of `completed` (`queued`, `in_progress`, `waiting`, `requested`,
`pending`) lands in `pending`. Read the unfinished Actions jobs for the head SHA instead, one line
per job with its name, status, labels and creation time
([GitHub](../../../reference/providers/github/pull-request/monitor.md#list-unfinished-jobs-for-the-head)).

A `queued` job has no runner yet, and its `labels` are its `runs-on` set. Report it as queued, with
its labels and its age since `created_at` (`test: queued on self-hosted,linux for 41m`), never as a
slow job. When the token can list runners (`GET /repos/<owner>/<repo>/actions/runners`, or
`GET /orgs/{org}/actions/runners` for an org pool; both need admin access), add the pool's
occupancy for that label set. Count the runners whose `labels[].name` include every job label: the
ones with `busy` true over the ones with `status` `online` (`9/9 busy`). A non-admin token gets a
403 there; report `runner capacity not readable with this token` rather than guessing. A check that
is not an Actions job (an app's check run, a commit status) has no job record, but its check-run
`status` still separates `queued` from `in_progress`, without a label.

The states call for different action, so the report names which one it is:

- **Running** (`in_progress`): the wait comes from the change and its tests. Keep polling; a job well
  past its usual duration is worth opening its log.
- **Queued behind a busy pool:** the wait is runner-fleet capacity, and nothing on the branch
  shortens it. Keep the cadence above, report the queue state when it changes rather than every
  poll, and raise capacity with whoever owns the pool instead of touching the change.
- **Queued with no online runner for the label:** nothing will pick it up. Route it per the
  babysit-prs [stuck-checks reference](../../babysit-prs/reference/stuck-checks.md)
  (`stuck_queued`). Age past the stuck threshold routes it there only when occupancy is unreadable
  or shows a free online runner matching the label: a job queued behind a busy pool stays a
  capacity report however long it waits (a 63-minute queue on `9/9 busy` is still capacity).

The claim, basis and recheck trigger for this section are in the
[GitHub provider reference](../../../reference/providers/github/pull-request/monitor.md#evidence).

Compare triggered workflows against the expected set from [create-open-and-report.md](create-open-and-report.md#25-record-expected-ci-workflows) §2.5. Flag mismatches.

**When any check shows `fail`, always read actual logs before classifying.** Use the prioritized fetch chain. The CLI's failed-log view is the last resort: it truncates at the CLI display layer ([GitHub](../../../reference/providers/github/pull-request/monitor.md#fetch-failed-logs)). The REST API path returns complete logs:

```bash
# Tier 1 — Annotations API (path/line/level/title/message — fix-location data)
# Sometimes alone is enough to classify (lint failures, type errors)
bash "<skill-dir>/scripts/fetch-annotations.sh" <pr-number> --failed --dir "<checkout>"

# Tier 2 — Full failure ZIP via the REST API (complete, untruncated). When the
# ${user_config.fetch_logs_max_bytes} option is a number other than the 52428800
# default (not empty, not a literal unexpanded token), append
# --max-bytes ${user_config.fetch_logs_max_bytes}
bash "<skill-dir>/scripts/fetch-failed-logs.sh" <run-id> --dir "<checkout>"
```

Tier 3, the last-resort interactive eyeball, is the CLI's failed-log view grepped for `##[error]`; it truncates on large logs ([GitHub](../../../reference/providers/github/pull-request/monitor.md#fetch-failed-logs)).

**Grep CI logs for `##[error]` annotations first, not `grep -i "error\|fail\|..."`.** GitHub Actions marks real errors with `##[error]`; a broad keyword grep matches cleanup steps, variable names, and incidental output (e.g., "Bad credentials" from a token cleanup step when the real error is a workflow validation failure). Fall back to broader searches only if `##[error]` returns nothing.

**Stop at the first complete picture.** Tier 1 annotations usually answer "what failed in this job?"; escalate to the Tier 2 full ZIP only when they don't pinpoint the cause.

### Inline vs subagent dispatch decision

Log work runs inline in the main session for fast classification, or in a CI-log-audit subagent (when your environment provides one) for verbose audits. Choose by uncertainty + token budget:

| Situation | Path | Why |
|---|---|---|
| Single failing check with a clear `##[error]` marker | **inline** Tier 1 → Tier 2 | The annotations + full-ZIP path is ~3-5K tokens; the agent needs the result now for the next action. Subagent overhead buys nothing |
| Default `fetch-failed-logs.sh <run-id>` (errors+warnings) | **inline** | Same as above |
| `--raw` mode (full ZIP dump) | **subagent** (or read selectively) | 50-500K tokens that pollute main context with content the agent only needs to grep through |
| `--audit` mode (groups + timing + suspicious patterns) | **subagent** | Verbose multi-section output |
| "Why did this PR pass when something looks off?" | **subagent** | Cross-job mask detection, perf-vs-baseline comparison, annotation-gap analysis |

**Why not a subagent for everything:** the default mode's 3-5K-token output is the answer the agent acts on, so a subagent for a single-response classification only adds overhead. A subagent earns its cost only when (a) verbose output would pollute main context, (b) persistent memory pays off, or (c) work runs in parallel. No audit subagent available → audit inline with the bundled script's `--audit` flags.

**Never guess at failure causes.** Common always-on-review workflow failures and their log signatures:

| Log signature | Meaning | Action |
|--------------|---------|--------|
| `Workflow validation failed` on an OIDC-based review action | PR modifies the workflow file, and OIDC requires the file to match the default branch | Expected when the PR touches that workflow. The readiness script's workflow-file exemption passes it when the base branch does not require it and its run loaded the base branch's copy; otherwise it blocks until it passes |
| Usage/quota exhaustion messages (e.g. `out of extra usage`) | The review bot's subscription limit | The lane reviewed nothing, so it is ABSENT ([readiness.md](readiness.md) Gate 2). Report the exact message and stand a local review in its place per B2 |
| `error_max_turns` or similar truncation | Reviewer ran out of turns before completing | The review may be incomplete: check whether it posted anything for this round; a lane that produced nothing is ABSENT per B2, with a local review in its place |
| OIDC / authentication errors | Token-exchange failure | Often intermittent: re-run the check. It blocks until it passes, unless `merge_guard_ignored_checks` names it |
| Actual code/tool errors | Real failure | Investigate |

Report the **exact error message** from logs, not a classification label.

## 3.1.5 Security scan evaluation (mandatory)

**Security scan results are always blocking. They must be evaluated before merge, regardless of PR type.** This covers any actor performing security scanning: check-run names containing "security", "guardian", "CodeQL", "Snyk", "Dependabot", or similar, and bot comments about secrets or vulnerabilities.

**Discovery, not hardcoding:** security tools change. Any check run or bot comment reporting a security finding triggers mandatory triage, whether or not the tool is in a known list.

For each security finding:

1. **Read the full PR comment:** scanners post finding details (secret type, file, commit SHA)
2. **Read the check-run details:** the PR's checks list with name, state and bucket ([GitHub](../../../reference/providers/github/pull-request/readiness.md#gate-1-list-the-checks))
3. **Classify each finding:**
   - **True positive** (actual secret leaked / real vulnerability) → block merge. Remove the secret, rotate credentials, then push a fix. Route through the 3.2 research-driven fix cycle
   - **False positive** (code examples, test fixtures, documentation) → document the rationale, and note that the repo owner should dismiss it in the scanning tool's UI/dashboard or its ignore config
   - **Not applicable** → document why
4. **Every finding must have an explicit classification.** No unclassified findings before merge

**When a security check run shows `FAILURE`:** triage it as above; the classification does not clear the check, and Gate 2 ([readiness.md](readiness.md)) holds the merge until it passes or `merge_guard_ignored_checks` names it. Record the disposition in the readiness verdict (Gate 3 in [readiness.md](readiness.md)).

## 3.2 CI failure resolution (evidence-backed)

**Goal: no fix on a guessed cause.** For each failed check:

1. **Read full failure context:** follow the prioritized chain in §3.1 above (annotations → full ZIP → last-resort CLI view) rather than broad keyword grep
2. **Explore:** read source files, check similar code, review the project's own rules, check `git log`
3. **Research** when the cause is not evident from the log and the code: check the specific error against official docs for the exact framework/version, via your environment's research skill when one exists.
4. **Present the proposed fix with evidence:** error, root cause, proposed fix, sources with URLs when researched, confidence level (HIGH/MEDIUM/LOW). If LOW, escalate. If MEDIUM, present trade-offs
5. **Implement** (only after 1-4): make the change, re-run the project's build/test/lint gate, commit. Push once per cycle, after every failed check is fixed and with any §3.3.2 review fixes, which wait for every reviewer on the head (§3.3.2 step 0); bring the body up to date first (§3.3.2 step 5)
6. **Loop restarts:** new push triggers 3.1 again. Track iteration count

**Stale branch recovery.** If CI fails because the branch is behind the default branch (merge conflicts, "branch is not up to date" errors, or tests failing on default-branch-only changes): read the decision below. When it updates the branch, resolve conflicts conservatively, push, and restart the monitor loop from 3.1; when it leaves the branch alone, report that and end the recovery. Unlike a code failure, the integration itself has no research gate; only conflicts requiring intent judgment do.

**The method comes from the shared decision.** Run [Decide and carry out the update](ready-for-review.md#decide-and-carry-out-the-update), adding `--base-fixed-failure` when the failure was fixed on the default branch. A refused update is no reason to open a fresh branch and PR.

**Escalation guard.** After **3 fix iterations**, stop and present a history table; the root cause may be environmental.

## 3.3 PR comment evaluation (workflow-gated)

**Fetch all comments deterministically** via the bundled script, never choosing API surfaces by agent judgment:

```bash
bash "<plugin-root>/scripts/fetch-all-pr-comments.sh" <pr-number> --dir "<checkout>"
```

Output: a JSON array sorted by `created_at`. Each object carries `type` (`general` | `review` | `inline`), `author`, `body`, `path`, `line`, `id`. The script hits all 3 GitHub API surfaces (issue-level comments, review-level comments, inline review comments), so none is skipped.

Every comment from an AI or human reviewer gets the **full workflow treatment**, not a glance and a thumbs-up: bot findings and "obvious" fixes are often wrong, so each finding is verified before anything changes.

### 3.3.1 Phase A: Evaluate all comments (batch)

Process every comment before fixing any, for a complete picture of what needs attention.

For **every substantive comment from every participant** (bot accounts with the `[bot]` suffix, human reviewers, and the PR author's own comments, skipping only LGTM/empty/emoji-only):

**Finding extraction for multi-finding comments:** AI review summaries often pack multiple findings into a single comment: markdown tables, numbered severity items, multi-paragraph analyses. Extract each finding as a separate work item. One comment with N findings = N individual evaluate cycles below. Reply with a per-finding classification table and one `<!-- d5 finding=` label marker line per finding, not one blanket reply. See [review-discipline.md](../../../reference/review-discipline.md) §2 for extraction rules (including the optional finding-extractor subagent).

**Repository triage rubric.** Before step 1, read the `## Review-bot triage rubric` section of `docs/conventions/source-control.md` at the PR's base branch, once per pass, as [config-resolution.md](../../../reference/config-resolution.md#review-bot-triage-rubric-docsconventionssource-controlmd) describes; no section means no rubric. For each bot finding a row matches, the row's disposition sets the expected classification and its confidence sets how much of step 2 the row replaces, within the rubric's limits (security and data findings are never dismissed; human comments are untouched). An `ask` row in an interactive session shows the user the finding and waits. With no one to answer (a CI lane, a `dontAsk` session), it never prompts: classify the finding UNCERTAIN, reply that the repository's rubric routes it to a person, leave the thread unresolved, and report it. Name the deciding row in the classification table's Evidence column.

1. **Explore:** read the referenced file/line, the surrounding code, and related files (for example, lines 1-100 before evaluating a comment about line 42)
2. **Research:** verify the specific technical claim against official docs (via a research skill when available); no assumptions. The sequence is explore → research → classify, never read → classify
3. **Classify** with evidence:
   - **VALID (fix now).** Research confirms the finding. Document: what's wrong, why, what the fix is
   - **VALID (defer).** Research confirms, and the finding is structural (needs its own planning pass), urgent and real but unable to land in this PR, or its fix is blocked on research this lane is not positioned to do (a claim that research cannot confirm stays UNCERTAIN). A small or medium finding is VALID (fix now); one fixed in this PR goes in a §3.3.2 review-fix commit rather than the original work's commits, and where an unrelated one lands is D4.6's scope test. **Provenance test first, before scope or fix size is weighed:** if the defect did not reproduce on the base branch, this change introduced it and it is VALID (fix now), never deferrable, whichever file it surfaced in, including a contract this change altered breaking an unchanged caller (D4.6, [review-discipline.md](../../../reference/review-discipline.md) §3). Only a defect that already reproduced on the base may defer: file it in your work-item tracker with evidence and the PR link, and cite that item's id in the D5 reply. A deferral the thread cannot resolve to an open item is a dropped finding. **No reachable tracker removes the deferral, never the reply:** the tracker is optional here ([SKILL.md](../SKILL.md) §Adapting to your environment) and its absence never blocks a phase. Without one, VALID (defer) is simply not available, so fix the finding now, or reply saying why the fix does not belong in this change, leave the thread unresolved, and report it for the user to place <!-- contract-restatement: D4.6-deferral-provenance --> <!-- contract-restatement: D4.6-deferral-grounding -->
   - **INCORRECT.** Research disproves the finding. Document: why the comment is wrong, with sources
   - **UNCERTAIN.** Research inconclusive. Escalate to the user

   **"Non-blocking" / "optional" / "nice-to-have" does not mean "ignore".** These modifiers describe merge-blocking status, not whether the finding is worth acting on. When research confirms a finding is valid: small or medium, related or not → VALID (fix now), placed by D4.6's scope test (a §3.3.2 review-fix commit in this PR, or its own PR for an unrelated one outside the files this PR touches); structural, urgent-but-cannot-land, or fix-blocked-on-research → VALID (defer) + tracked work item, but only after the D4.6 provenance test passes: a defect this change introduced is VALID (fix now) at any size. **Never merge past a confirmed-valid finding with neither a fix nor a tracked issue.** The choice is always "fix now or ticket it", subject to two repository-declared conventions: (a) when `docs/conventions/source-control.md`'s `## Review-bot triage rubric` declares a convergence policy for `[info]`-only items on passing heads (e.g., fix valid round-1 cosmetic nits cleanly, then converge on round 2+ without standalone `[info]`-only pushes), honor that rubric and classify non-pushed `[info]` items `INTENTIONAL` citing the rubric; (b) when the repository pauses new advisory issue filing (e.g., `docs/conventions/pr-ready-and-follow-ups.md`), record deferred pre-existing advisories under `## Follow-ups` with `Pre-existing (advisory):` instead of filing a tracker issue. <!-- contract-restatement: D4.6-deferral-provenance -->
4. **React to the specific comment** via the comment's reactions endpoint ([GitHub](../../../reference/providers/github/README.md#review-surfaces)) (`+1` VALID, `-1` INCORRECT, `eyes` UNCERTAIN). For **bot accounts** (login ends in `[bot]`): react autonomously. Mixed-finding comments: `+1` if any VALID. For **human reviewers**: pause for user approval before reacting. **Verify the reaction posted** via a GET on the same endpoint filtered by your posting identity and the reaction's content; the POST can silently fail (rate limit, permission)
5. **Reply with evidence:** every comment gets a direct reply with research backing. Use the consuming project's bot-identity wrapper for these writes when it has one, else plain `gh`. **Route by comment source, required and not interchangeable:** **inline review comments** (diff-anchored, `pulls/comments`) must reply threaded → a reply to that comment ([GitHub](../../../reference/providers/github/pull-request/monitor.md#reply-on-an-inline-thread)) so the reply lands under the source thread, never a detached issue comment. **General PR comments** (`issues/comments`, no thread) → post a new issue-level comment with thread context in the body. **Review-level comments** (`pulls/reviews`, no thread) → post a new issue-level comment addressing the review. A detached issue comment answering an inline finding orphans the reply from the thread the reviewer tracks: a routing error

**After evaluating all comments**, present a classification table:

```markdown
| # | Reviewer | Comment | Classification | Evidence |
|---|----------|---------|---------------|----------|
| 1 | claude[bot] | "Missing null check on line 42" | INCORRECT: parameter is non-nullable by type | [sources] |
| 2 | chatgpt-codex-connector[bot] | "Race condition in handler" | VALID (fix now): confirmed by research | [sources] |
| 3 | human-reviewer | "Consider extracting to helper" | VALID (fix now): small refactor, review-fix commit | [sources] |
| 4 | claude[bot] | "Split this module's persistence layer" | VALID (defer): structural, needs its own plan | Tracked work item |
```

### 3.3.2 Phase B: Fix all valid findings (batch, then single push)

After all comments are evaluated and responded to, implement all VALID (fix now) fixes in a single batch:

0. **Wait for every reviewer on the current head before pushing.** Every reviewer check run on the head SHA ([GitHub](../../../reference/providers/github/pull-request/monitor.md#read-the-heads-check-runs)) is completed, and every comment-only reviewer has landed its round or reached its Gate 5 bound in [readiness.md](readiness.md). A finding arriving after the push needs a second push, and each push starts a full CI run and cancels the one in flight. Fix while you wait; hold only the push. Any §3.2 CI fix from this cycle goes in the same push
1. **For each VALID (fix now) finding**, follow the full workflow: explore the fix context, verify the *fix* approach (not just the finding), implement by changing only the lines the finding names (any other edit needs its own finding; `/review:quality-gate` owns this review-fix rule). Fix every instance of the finding's class in the PR's diff, not only the flagged line: each instance is a line the finding names. Re-run the project's build/test/lint gate (including `scripts/pre-pr-check.sh` when the repository ships it) after each fix. When the finding is about behavior rather than wording or style, write the test first: it fails on the current head for the reason the finding gives, and the fix turns it green (D6 of the per-iteration checklist in [monitor.md](monitor.md)). When nothing in the project's tests can reach that behavior, the D7 reply says so
2. **Stage each fix's files:** `git add <specific-files>`
3. **Commit each fix** as D6 does, through `/source-control:commit` so the resolved subject convention applies
4. **Single push:** all fixes go up in one push, triggering one new monitoring cycle. Write any PR body or label change before this push, not after it: a body or label edit re-runs every workflow that triggers on `edited` or `labeled`, beside the push's own run. The one exception is step 6's stale mark, which runs after the push: a push that is refused must not leave a stale line on media that still show the head
5. **Keep the body on the current head.** With `pr_body_refresh` on (SKILL.md's "PR body refresh" bullet), when the push makes a body section stale (what changed, the verification section, its `Left out:` line), read the body, rewrite only those sections, and post it with `gh pr edit <pr> --body-file <file>` just before the step 4 push, never as a comment. Keep every other line as it is: the linkage line, the reviewer-media block from `<!-- reviewer-media:start -->` through `<!-- reviewer-media:end -->` (only the [`media` action](media.md) writes between those markers), `Draft:` lines, `## Follow-ups`, the attribution footer and any `Merge-Risk:` line. Save the body you read and run `bash "<skill-dir>/scripts/check-gate-lines.sh" <current-file> <file>`; on any exit but 0, post nothing and report the lines it names, since a gate reads them. Rerun the §2.4.2 gates of [create-body-and-gate.md](create-body-and-gate.md) (and `scripts/check-pr-contract-local.sh` when the repository ships it) on the file, and apply [create-open-and-report.md](create-open-and-report.md) §2.4.3's "Preview the body" rule. The evidence comment keeps its own update-in-place rule ([evidence.md](evidence.md))
6. **Mark stale reviewer media.** `push-branch.sh` does this on the operator path. After a lane's push, or one made another way, run `python3 "<skill-dir>/scripts/media.py" stale <pr> --repo <owner>/<repo>`: it edits the body only when its reviewer-media section shows a commit other than the head ([media.md](media.md), "Stale media"), and does nothing on a body with no such section.
7. **Hand back to reviewer media.** After the stale mark, invoke `/review:reviewer-media <pr> --handoff` when it resolves; its [convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/reviewer-media.md#the-policy) decides whether a push rebuilds the media. It gates nothing.

**Why batch?** Each push restarts the monitoring loop (3.1) and a full CI run, so one push per fix costs N cycles and N CI runs instead of 1.

### 3.3.3 Phase C: Re-monitor (loop restarts)

After the push:

1. The monitoring loop (3.1) restarts automatically: new push = new cycle
2. CI runs against the updated code
3. **Request re-review from comment-only actors:** if a bot's findings were fixed, request a fresh review so it can validate the fixes:
   - Trigger **"on every push"**: it re-reviews automatically; wait
   - Trigger **manual/smart**: post a comment with the trigger phrase its record in [reviewer-shapes.md](reviewer-shapes.md) states rather than assuming it re-fires on its own or guessing a phrase for a reviewer with no record
4. Security scans re-run
5. **Repeat from 3.3.1** if new substantive comments arrive
6. Continue until no new comments arrive and all readiness gates pass

**This is the convergence loop:** evaluate → respond → fix → push → re-monitor → repeat until clear. The monitoring report (3.4) comes only when no comments need attention and the full readiness checklist passes.

### 3.3.4 Comment evaluation gotchas

- **Never react or classify before validating.** No thumbs-up, thumbs-down, "VALID" or "INCORRECT" label until exploration and validation complete. The sequence is always: explore → validate (research when the code alone does not settle the claim) → classify → react → reply
- **Zero false positives in classification.** A wrong INCORRECT is worse than a wrong VALID: the first dismisses a real issue, the second only does extra work. When in doubt, classify UNCERTAIN and escalate
- **Research first, classify second, regardless of AI reviewer confidence.** A bot calling something a "critical bug" with high confidence doesn't make it critical
- **Don't fix what research says is wrong.** If research disproves a comment, reply with evidence and react with thumbs-down; never implement a "fix" for a non-issue because a bot said so
- **Verify empirically when possible.** For claims about CLI behavior, API responses, or tool output, run the command and check. Empirical evidence > documentation > prior research > intuition
- **Escalation guard.** After **3 evaluate-fix-push cycles** with the same reviewer posting new comments, stop and escalate to the user: the reviewer may be generating noise, or there may be a fundamental disagreement
- **A reviewer's completion signal is a per-reviewer fact. Read its record, don't assume one.** Where a round lands (check run, review body, inline comments, an emoji reaction, or some mix), which push a comment belongs to, and how long a round takes differ per reviewer and are recorded in [reviewer-shapes.md](reviewer-shapes.md). A reviewer with no record there gets the flat Gate 5 cooldown: waiting on a signal no record promises stalls the loop as surely as declaring readiness too early ends it
- **A reviewer that did not fire needs its own trigger phrase, not a retry.** Silence from a discovered reviewer is as often a round that never started as a round with no findings; its record says which artifacts each state produces, so read the state off those before acting. When the round never started, re-fire it with the phrase its record names. With no record, report the silence rather than inventing a trigger
- **Use the bundled script rather than selecting API surfaces by judgment.** The CLI's PR view of comments and reviews misses inline review comments ([GitHub](../../../reference/providers/github/pull-request/monitor.md#why-the-comment-script)). Always invoke the bundled `fetch-all-pr-comments.sh`, which deterministically hits all 3 surfaces
- **Never mark a comment addressed without verifiable evidence on GitHub.** Model memory of "I replied" or "I pushed the fix" is not evidence; compaction can lose it between iterations. Re-query GitHub to verify: reaction exists, reply exists, commit pushed, follow-up posted, bot-authored thread resolved (inline only; human/own excluded). "Done" = GitHub shows evidence. See [review-discipline.md](../../../reference/review-discipline.md) §3 verification gates
- **Resolve bot-authored inline threads once dispositioned; never human or own.** Once every finding in an inline review comment opened by a bot reviewer carries an eligible disposition, resolve that thread (D7.5, author- and classification-conditional). The eligible dispositions are a D6 fix pushed and cited by the D7 follow-up, a fix in a linked PR the reply cites (D4.6 scope test), a `VALID (defer)` grounded per D4.6 with the item id cited, or `INCORRECT` with counter-evidence posted. One dispositioned finding never makes a multi-finding thread eligible: resolving drops its remaining comments from the readiness count, so an unaddressed finding inside it would vanish. A single `UNCERTAIN` escalates and holds the whole thread open. **A `VALID (defer)` never clears the gate for a merge this same session performs:** route it to an independent adjudicating context, or leave the thread unresolved and do not merge (`review-discipline.md`, "Who authorizes a resolution that ships no fix"). Leave human-authored threads for the human to close; never resolve your own. Detect bot at resolution time via GraphQL `author.__typename == "Bot"` (GraphQL login omits the `[bot]` suffix REST shows). Open bot-thread count is a visible signal to reviewers. Leaving bot threads unresolved after fixing undermines the audit trail <!-- contract-restatement: D7.5-thread-eligibility --> <!-- contract-restatement: D7.5-merge-authorization -->
- **Filter your own prior replies during rescan.** Comments from your own posting identity carrying a D5 label marker line (`<!-- d5 finding=`) or, from before the marker, the classification-table pattern (`| # | Finding | Classification |`) are not findings. They are prior replies. Skip them during finding extraction. See [review-discipline.md](../../../reference/review-discipline.md) §1 step 1

## 3.4 Final monitoring report (readiness-gated)

**Do not declare convergence until the full [readiness checklist](readiness.md) passes.** Run all 7 of its gates before presenting the monitoring report; no "close enough" for merge readiness.

**The readiness checklist includes a 2-minute cooldown** after the last check-run completion or comment arrival. If a new comment or check result arrives during cooldown, restart the cooldown.

When all readiness gates pass:

```markdown
## PR Monitoring Complete: All Readiness Gates Passed

**PR:** #N, title
**Check runs:** X passed, Y skipped, Z named in merge_guard_ignored_checks
**Security:** [scanner] evaluated, N findings classified
**Comments:** X from N reviewers, Y fixed, Z deferred (structural, urgent, or fix blocked on research; item ids), W incorrect
**Review threads:** 0 unresolved
**Review lanes:** [each lane on the checks roster: productive, or ABSENT with what was run locally in its place]
**Cooldown:** 2+ min since last activity
**Fix iterations:** N
**Failures classified:**
- `<check>`: FAILURE, [exact reason from logs]
**All readiness gates passed. Recommend merge.**
```

**After presenting the readiness report, self-terminate the Monitor watch** (same protocol as 3.0.5). After a later push, the next `/source-control:pull-request monitor` invocation re-arms via 3.0.1.

**If any gate fails**, present which gates failed and what action is needed, leading with any action that needs the user (a decision, an approval, a human reviewer's thread). Never suggest merge with open gates, even in `full` mode.

## 3.5 Monitor integration

The monitor phase arms a background watch via §3.0.1 and re-arms it at each deadline; the user does not need to invoke `/loop`.

**Where to run it: the same session that owns the branch.**

Monitor runs in the session that owns the branch: the session that created the PR, or, when a dispatched subagent created it, the session that dispatched it (see the top of [monitor.md](monitor.md)), because:

1. Monitor writes to the PR branch (pushes CI fixes, rebases, posts comments)
2. Writing requires being checked out on that branch
3. Git enforces one-branch-per-worktree, so no second session can check out the same branch
4. Therefore: monitor runs in the session that owns the branch

```text
Session A: feat/feature-x → create PR → /source-control:pull-request monitor (arms watch) → keep working or idle
Session B: feat/feature-y → different branch, different worktree → code the next thing
```

When a watch notification reaches the session: [Monitor tool](https://code.claude.com/docs/en/tools-reference#monitor-tool).

**For read-only status checks from any session:** use `/source-control:pull-request status`, which only calls `gh` commands and needs no branch checkout.

**Key behaviors:**

- **Self-termination on merge/close/readiness-pass:** the poll script exits on MERGED/CLOSED; `TaskStop` also fires from monitoring logic
- **Zero cost during idle periods:** Monitor fires only when the filter emits
- **Full monitoring on state changes:** when a check run completes or a new comment lands, the emitted line wakes the model and the full 3.1-3.4 logic runs
- **Session-scoped:** we treat the watch as ending with the session. After a `--resume`, §3.0.1's idempotency check re-arms it when no watch is running
- **Manual cancel:** "stop the PR monitor" or `TaskStop <id>`

- **Pointer**: when deciding whether a watch survives `--resume`, fetch
  [Run prompts on a schedule, Limitations](https://code.claude.com/docs/en/scheduled-tasks#limitations)
  live.

**Cloud sessions (`CLAUDE_CODE_REMOTE=true`):** §3.0.0's baseline poll handles event delivery, with the PR-activity subscription waking the session early on reviews and failed checks. Check `CLAUDE_CODE_REMOTE` before arming.

**`/loop` fallback:** when Monitor is unavailable, `/loop 2m /source-control:pull-request monitor` gives the same coverage at a full model turn per interval. Monitor is the default for active CLI sessions.
