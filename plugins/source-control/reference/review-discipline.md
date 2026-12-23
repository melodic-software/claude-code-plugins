# Shared per-PR review discipline

Plugin-scope shared reference: the canonical home of the review discipline shared by
`/source-control:pull-request` (single-PR monitor) and `/source-control:babysit-prs` (all-PR
fleet loop). Both skills' always-loaded checklists are compact skeletons citing this file, the
single committed copy of the rules. Workers dispatched by either skill cite this file directly,
never a sibling skill's router.

Restating a clause of this file elsewhere is a declared act: the copy carries a
`contract-restatement` marker naming the clause, and CI holds that passage to this file's
qualifiers within its own bounds. This file declares the same markers around the passages it
owns, so the rule is measured where it is written, not anywhere in the file. An untagged copy is
reported. Reducing a restatement to a pointer is always the stronger answer; the marker makes a
new copy visible enough to argue about, not copying cheap. The clause set and its qualifiers live
in the marketplace's own `scripts/contract-clause-registry.json`.

The deterministic companion scripts live in the plugin's `scripts/` directory:

- `${CLAUDE_PLUGIN_ROOT}/scripts/fetch-all-pr-comments.sh <pr>`: fetches every comment from all
  3 GitHub API surfaces (issue-level, review-level, inline review comments) as one JSON array
  sorted by `created_at`, each object carrying `type` (`general` | `review` | `inline`),
  `author`, `body`, `path`, `line`, `id`; use the script rather than selecting API surfaces by judgment: an agent
  that picked `gh pr view --json comments,reviews` missed inline findings.
- `${CLAUDE_PLUGIN_ROOT}/scripts/babysit-readiness-gate.sh <pr>`: mechanical under-decomposition
  gate (§2).

## Contents

- [1. Evidence-based comment state](#1-evidence-based-comment-state)
- [2. Structured finding extraction](#2-structured-finding-extraction)
- [3. Per-finding D1–D7 verification gates](#3-per-finding-d1d7-verification-gates)

## 1. Evidence-based comment state

GitHub is the source of truth, not model memory, not prior-iteration state, not comment counts.
Compaction loses classification state; comment-count heuristics miss edits, deletions, and
multi-finding comments. Every pass re-derives comment state from GitHub:

1. **Filter out own prior replies.** Comments authored by your own posting identities
   (`gh api user --jq .login`, plus any project bot identity, the same set the readiness gate's
   `--self` / `--extra-self` covers) that are classification replies are not findings. A reply
   is one when a line in it opens with the D5 label marker `<!-- d5 finding=` (§2), or, for a
   reply posted before the marker existed, when it carries the
   `| # | Finding | Classification |` table pattern. Skip them. Own follow-up
   replies citing commit SHAs are also not findings. Only comments from other authors are
   potential finding sources.
2. **Classify each remaining comment** as addressed or unaddressed by checking GitHub for
   evidence:
   - **Addressed (skip):** the comment has a substantive reply (from any author) containing
     both: (a) a classification token (VALID, INCORRECT, UNCERTAIN, or INTENTIONAL), and (b) evidence (code
     reference, test output, or reasoning).
   - **Unaddressed (process):** no reply meeting both criteria. "Noted" or "will fix" without
     classification + evidence does not count.
3. **Extract findings** per §2. One comment may contain multiple work items.

## 2. Structured finding extraction

AI review summaries (claude[bot], codex, cursor, etc.) and detailed human reviews often pack
multiple findings into a single comment: markdown tables, numbered severity items,
multi-paragraph analyses. Each finding is a separate work item requiring its own §3 cycle.

**Extraction rules:**

- One comment with N findings = N entries in the work-item list
- Each finding gets its own D1–D7 cycle (read, explore, validate, classify, reply, fix,
  follow-up)
- Findings are tracked individually. Addressing 3 of 5 findings in a comment means 2 remain
  unaddressed
- Reply with a per-finding classification table (not one blanket reply for the whole comment)

**Finding identification signals:**

- Numbered or bulleted items with severity labels (CRITICAL, IMPORTANT, SUGGESTION, P0/P1/P2/P3, and `[error]`/`[warning]`/`[info]` in `automation-review-pull-request:v1` summaries)
- Markdown table rows with file/line/description columns
- Bullet lists where each bullet describes a distinct code concern
- Multiple `###` sub-headings each addressing different files or concerns

**Per-finding classification table format** (reply on the comment):

```text
| # | Finding | Classification | Evidence | Reacted |
|---|---------|---------------|----------|---------|
| 1 | <summary> | VALID: fixing | <evidence> | 👍 |
| 2 | <summary> | INCORRECT | <evidence why wrong> | 👎 |
| 3 | <summary> | VALID (defer) | <structural, urgent, or fix blocked on research: why; item id> | 👍 |
| 4 | <summary> | INTENTIONAL | <the decision or constraint that makes it deliberate> | 👀 |

<!-- d5 finding=1 label=VALID lane=<lane> -->
<!-- d5 finding=2 label=INCORRECT lane=<lane> -->
<!-- d5 finding=3 label=VALID-defer lane=<lane> -->
<!-- d5 finding=4 label=INTENTIONAL lane=<lane> -->
```

The reaction is per-comment (GitHub allows one reaction type per user per comment). Post it
before the reply, so reviewers scanning a PR see 👍/👎 without expanding threads.

**Label marker, one line per finding, required in every D5 answer.** Below the table, write one
`<!-- d5 finding=<#> label=<LABEL> lane=<lane> -->` line for each row, with nothing else on the
line. This holds for every answer, inline or issue-level, including the answer to a reposted
finding. The marker goes beside the table and never replaces it: the readiness gate (below)
credits table rows only, so a reply holding prose and markers with no table counts as
unclassified. Prose such as "same disposition as on `<sha>`" may explain the answer, but the
table row and the marker still state the label. Field values:

- `finding`: the row's `#`.
- `label`: the row's classification, written with no spaces: `VALID` for VALID (fix now),
  `VALID-defer` for VALID (defer), or `INCORRECT`, `UNCERTAIN` or `INTENTIONAL`.
- `lane`: the review lane that raised the finding, written as the REST API's `user.login` for
  the finding's comment, `[bot]` suffix included (`claude[bot]`, never `claude`).

The marker replaces the shapes that carry no machine-readable label: a `| Finding | Verdict |`
table, a line such as "Acknowledged, no change.", or a label stated only in prose. A reader of
these answers also accepts two other forms that carry a label: a classification table with no
markers, from a reply posted before the marker existed, and the pr-unblock lane's own fixed
`**pr-unblock / address-feedback: <LABEL>, <state>**` line, which is that lane's label line in
place of the marker.

**Subagent dispatch for multi-finding comments:**

When a comment's findings and their evidence would crowd the main context, dispatch a
finding-extractor subagent with the prompt below instead of extracting inline. The subagent:

1. Preserves main session context. Large comment bodies + per-finding investigation evidence
   stay in the subagent's context window; only the structured ledger returns
2. Structurally enforces the per-finding work-item shape. The subagent returns a fixed-schema
   ledger; missing entries trigger main-session escalation
3. Is scope-fenced. Allowed: read PR-branch files + `gh api` against the specific PR;
   forbidden: edits, commits, pushes, reactions, replies on GitHub (those stay in the main
   session)

**Subagent dispatch prompt (compose verbatim, substitute `<PR>`, `<COMMENT_ID>` /
`<REVIEW_ID>`, and `<absolute-worktree-path>`):**

```text
Extract individual findings from the multi-finding bot/human review at:
  https://github.com/<owner>/<repo>/pull/<PR>#issuecomment-<COMMENT_ID>
  (or pull/<PR>#pullrequestreview-<REVIEW_ID>)

Allowed scope (read-only on PR branch <BRANCH>):
- `gh api repos/<owner>/<repo>/issues/<PR>/comments` and per-id endpoints
- `gh api repos/<owner>/<repo>/pulls/<PR>/{comments,reviews}` and per-id endpoints
- `Read` / `Grep` / `Glob` against the repo working tree at the PR's assigned
  worktree. Every path is absolute under `<absolute-worktree-path>` (or an
  explicit absolute `${CLAUDE_PLUGIN_ROOT}/…` path for bundled plugin references);
  never a bare relative path that resolves against the session's default checkout
- `Bash` for git inspection (`git -C "<absolute-worktree-path>" show`, `git -C
  "<absolute-worktree-path>" log`, `git -C "<absolute-worktree-path>" diff`). Never
  state-mutating and never bare `git` without `-C "<absolute-worktree-path>"`

Forbidden:
- Any Edit / Write of repo files
- Any `git add` / `git commit` / `git push`
- Any reaction / reply / comment POST to GitHub
- Any Skill invocation other than read-only exploration

Return a single markdown ledger with this exact shape (one row per finding):

| # | Severity | File:Line | Finding (≤120 chars) | Validation status | Evidence | Suggested classification |
|---|---|---|---|---|---|---|
| 1 | CRITICAL | path/to/file.cs:42 | <one-line summary> | VERIFIED: code matches claim | <quote 1-3 lines of code or test output or doc text> | VALID (fix now) |
| 2 | IMPORTANT | path/to/file.cs:73 | <one-line summary> | INCORRECT: code already does X | <counter-evidence> | INCORRECT |
| 3 | SUGGESTION | path/to/file.md:12 | <one-line summary> | UNCERTAIN: behavior depends on Y | <what's missing> | UNCERTAIN |

Ledger constraints:
- Severity column must match the parent comment's severity labels verbatim (CRITICAL / IMPORTANT / SUGGESTION / P0 / P1 / P2 / P3 / `[error]` / `[warning]` / `[info]`)
- Validation status must come from your own code reading, not a paraphrase of the bot claim
- Evidence must cite line numbers + verbatim snippets (≤3 lines) or direct command output
- Suggested classification must be one of: VALID (fix now) | VALID (defer) | INCORRECT | UNCERTAIN | INTENTIONAL. VALID (defer) only for a structural, urgent-but-cannot-land, or fix-blocked-on-research finding; a small or medium one is VALID (fix now), placed per D4.6's scope test
- One row per finding. If the parent comment has 6 findings, the ledger has 6 rows. No collapsing.

If the parent comment is genuinely single-finding, return a 1-row ledger anyway.

Report only the ledger + a one-line summary count ("Extracted N findings: X CRITICAL, Y IMPORTANT, Z SUGGESTION"). No prose framing.
```

**Main-session contract after the subagent returns:**

1. Receive the ledger. Verify the row count matches the source comment's finding count
   (independent count via grep on the parent comment body for severity markers)
2. For each ledger row, the main session runs D4.5 (react) + D4.6 (ground any `VALID (defer)`:
   provenance and scope tests first; tracker item filed and verified before the D5 reply cites it) + D5
   (reply with the per-finding sub-row from the ledger) + D6 (fix if `VALID (fix now)`) + D7
   (follow-up SHA) with verification gates between each step. A subagent ledger row saying
   `VALID (defer)` is a classification, not a grounding. D4.6 runs on it like any other
3. The subagent ledger is the D1–D4 work product. The main session never skips D4.5–D7 by
   trusting the ledger alone. The ledger feeds the work, it doesn't replace it

**Inline extraction** follows the same ledger shape: one row per finding, never one work item
per comment. Multi-finding comments treated as single work items produce near-zero per-finding
D1–D7 cycles, with dozens of findings glossed in one pass.

**Mechanical enforcement (gate, not prose):** prose wording alone still under-decomposed in
practice, so a gate enforces it:
`bash "${CLAUDE_PLUGIN_ROOT}/scripts/babysit-readiness-gate.sh" <pr>` counts source findings
(lines carrying a severity marker in reviewer comments) vs classification rows (VALID/INCORRECT/UNCERTAIN/INTENTIONAL
in your replies) and exits non-zero when rows < findings. The ledger shape above says how to
decompose; the gate enforces that you did. An iteration cannot complete while it
reports `READINESS_BLOCKED`. It says nothing about whether the PR can merge; that is the merge
gate's `ready` field alone
(`${CLAUDE_PLUGIN_ROOT}/skills/babysit-prs/reference/safety.md`
"Two Gates, One Merge-Ready Authority").

**What the gate counts:** totals, not comment by comment, and only findings that carry a
severity marker. It counts one finding per marked line, not per marker, and skips negated or
zero-tally mentions (`No CRITICAL or IMPORTANT issues`, `0 SUGGESTION`, `CRITICAL: 0`). On
`automation-review-pull-request:v1` summaries, `[error]` and `[warning]` lines count as findings
while `[info]` lines on `outcome=pass` stay non-blocking advisories. Findings
with no marker (plain bullets, table rows or sub-headings) escape both the gate and a grep for
markers, so for those, step 1 above counts findings by reading the comment. Two findings on one
marked line count once, so decompose them by reading, not by the gate's number.

**Over-count recourse:** when the gate still counts a line that is not a finding (a summary
sentence restating a tally, a continuation line that repeats a severity word), add a
classification row for that line (`INCORRECT`, noting it is a summary, not a finding) rather than
editing the reviewer's text or skipping the gate.
A severity marker in your own replies outside
a classification row counts as a finding too, so keep severity words out of follow-up and other
prose replies.

## 3. Per-finding D1–D7 verification gates

D steps operate **per-finding**, not per-comment. One comment with 5 findings = 5 individual
D1–D7 cycles. Exploration and validation must run on the PR's head branch.

`<checkout>` and `<owner>/<repo>` are as the GitHub monitor reference's
[Resolve PR identity](providers/github/pull-request/monitor.md#resolve-pr-identity) defines them:
the checkout of the PR's repository the session works on, and the repository
`bash "${CLAUDE_PLUGIN_ROOT}/skills/pull-request/scripts/target-repo.sh" --dir "<checkout>"`
prints. Every command below names them, so none depends on the shell's directory. On a triangular
flow the PR's base repository takes `<owner>/<repo>`'s place, named explicitly.

- [ ] D1. Read full finding context (parent comment body + surrounding findings)
- [ ] D2. Explore referenced code on the PR branch
- [ ] D3. **Validate the claim**. Verify against actual code before trusting. Research
  non-trivial claims rather than implementing a fix based solely on a bot's assertion. **Blast radius:**
  when the fix would change a shared artifact (a reusable workflow or action, shared config, a
  published package), list its consumers and check the change against each before D4
- [ ] D4. Classify with evidence: VALID (fix now) / VALID (defer) / INCORRECT / UNCERTAIN /
  INTENTIONAL. Classification must cite evidence from D2–D3. `VALID (defer)` must pass D4.6's scope test.
  `INTENTIONAL` is for a finding that describes the code correctly where the code is that way on
  purpose: the D5 reply states the reason (the decision, contract or constraint that makes it
  deliberate), no code changes, and no tracker item is filed. It is not available for a defect this
  change introduced, which D4.6's provenance rule keeps `VALID (fix now)` ([2026-10-25 decision record](https://github.com/melodic-software/claude-code-plugins/issues/7642#issuecomment-6402548080)).
  The classification carries a `Basis:`, `verified` with the `file:line`, tool output, or URL,
  or `judgment` (never on a consequential finding: cross-repo, shared infrastructure,
  irreversible, or security). A consequential verdict the evidence cannot settle is withheld:
  classify it UNCERTAIN and name the evidence that would settle it. Contract:
  [`${CLAUDE_PLUGIN_ROOT}/context/recommendation-basis.md`](../context/recommendation-basis.md);
  full convention: [recommendation-basis](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/recommendation-basis/README.md#basis-label)
- [ ] D4.5. React to the parent comment via `gh api .../reactions`. One reaction per comment
  (not per finding). **Tiebreaker for mixed-finding comments:** `+1` if any finding is VALID
  (signals action taken), `-1` only when all are INCORRECT, `eyes` when all UNCERTAIN or INTENTIONAL, or a
  mix of those with INCORRECT and zero VALID. Use `pulls/comments/<id>/reactions` for inline
  review comments. **Exemption:** PR review bodies have no reactions endpoint in the REST API, so
  skip the reaction there; the D5 reply is the audit signal
  - [ ] **verify reaction exists:** GET the same reactions endpoint filtered on
    `.user.login == "<posting-identity>"` and `.content == "<reaction>"`, the reaction just
    posted. Non-zero confirms; a reaction left by an earlier pass with other content does not
- [ ] D4.6. **Ground a `VALID (defer)`.** <!-- contract-restatement-begin: D4.6-deferral-grounding --> A deferral ships the change without the fix, so it
  counts as a disposition only when it is durable and someone else can find it: file a tracker
  item carrying the finding's own evidence, meaning the reviewer's claim, your D2–D3 validation, and
  the file and line it lands on, and cite that item's id in the D5 reply. A deferral whose only
  record is prose in a review thread is a dropped finding, and the thread stays open.
  **No reachable tracker removes the deferral, never the reply.** A consumer with no tracker
  integration, or a creation attempt that fails, cannot produce that durable record, so
  `VALID (defer)` is simply not an available disposition there. It does not stall D5 and it does
  not stall the phase: fix the finding now instead, and when the fix genuinely does not belong in
  this change, post the D5 reply saying exactly that, leave the thread unresolved, and surface the
  finding in the run's report for the user to place. An ungrounded deferral is not one of the
  records D7.5 accepts, so the thread stays open and nothing merges over it
  <!-- contract-restatement-end: D4.6-deferral-grounding -->
  - [ ] **Place the fix; defer only what cannot be fixed now (scope test).** <!-- contract-restatement-begin: D4.6-unrelated-fix-placement --> A small or
    medium finding is `VALID (fix now)`. One about the task is fixed in this PR in a review-fix
    commit, separate from the original work. An unrelated one lands in this PR only when it is in a
    file the PR already touches; otherwise it goes in its own small PR with no tracker item, and
    the reply cites that PR (D7.5). A lane that cannot open a PR replies saying where the fix
    belongs, leaves the thread unresolved, and reports it. A project changes this placement in its
    own CLAUDE.md or AGENTS.md. `VALID (defer)`, and the tracker item behind it, is only for a
    finding that is structural (large enough to need its own planning pass), urgent and real but
    unable to land in this PR, or whose fix is blocked on research this lane is not positioned to
    do (a claim research cannot confirm stays `UNCERTAIN`). Filing is never busy work: no item for
    a nit or a speculative concern
    <!-- contract-restatement-end: D4.6-unrelated-fix-placement -->
  - [ ] **Never defer a finding this change introduced.** <!-- contract-restatement-begin: D4.6-deferral-provenance --> The discriminator is the behavior on
    the base branch, never the file the finding surfaced in: if the defect did not reproduce
    before this change, this change introduced it, and it is `VALID (fix now)`. Fix it, or
    revert the cause. That covers a contract this change altered breaking an unchanged caller;
    the caller's file being untouched is evidence about provenance, never a qualifier that
    licenses deferral. `VALID (defer)` is available only for a defect that already reproduced on
    the base branch. Provenance decides this, never severity: a self-introduced regression
    wearing a low-severity badge is still a regression this change is shipping
    <!-- contract-restatement-end: D4.6-deferral-provenance -->
  - [ ] **Repository convergence policy for `[info]`-only items on passing heads.** When a
    repository's `docs/conventions/source-control.md` (`## Review-bot triage rubric`) declares a
    no-push convergence rule for `[info]`-only cosmetic suggestions on passing heads (for example,
    fixing valid round-1 cosmetic nits cleanly while converging on round 2+ without standalone
    `[info]`-only pushes when `outcome=pass` and CI is green), honor that policy: fold valid
    `[info]` items into a push only when a `[warning]`/`[error]`/CI failure already requires one,
    and otherwise classify them `INTENTIONAL` citing the rubric (never applying this carve-out to
    security findings, `[error]`/`[warning]` defects, or regressions this change introduced).
  - [ ] **Give each summary advisory a disposition, as a thread gets one.** An advisory line in a
    review summary comment (a pre-existing defect on an unchanged line that a changed line calls)
    opens no thread and never holds the merge, so on an auto-merging PR nothing else catches it.
    Fix it in this PR when the scope test above places it here; otherwise ground it as a
    `VALID (defer)` above, whatever its size, and post the D5 reply as a conversation comment
    answering the summary. When the project's own CLAUDE.md or AGENTS.md pauses new issue
    filing, list it instead under a `## Follow-ups` heading in the PR body. Each entry starts with
    the fixed marker `Pre-existing (advisory):`, followed by its permalink and the changed line
    that calls it. That marker is the entry's reader: when the pause lifts, the sweep the
    project's pause line names searches merged PRs' bodies and review summaries for it and files
    each entry as an issue, so the record stays durable and findable, the bar above. Only the
    tracker item is replaced: the D5 classification reply on the summary is still posted, and it
    cites the Follow-ups entry. Inline threads keep every rule above unchanged
  - [ ] For a filed tracker item, record the work class it was filed under, because it bounds
    when the finding gets addressed: an autonomously-drainable class is a materially stronger
    deferral candidate than a human-gated one, whose latency is unbounded
  - [ ] **verify the item exists:** for a filed tracker item, re-query it by id and confirm it is
    filed and open before the D5 reply cites it. A cited id that does not resolve is the dropped
    finding this step exists to prevent. For a Follow-ups entry, read the PR body back and
    confirm the entry is under `## Follow-ups` with its `Pre-existing (advisory):` marker
- [ ] D5. Reply with the per-finding classification table + evidence (before fixing). Table
  format per §2, which includes the Reacted column and the required `<!-- d5 finding=` label
  marker line for each finding. **Route the reply by comment type, required
  and not interchangeable:** inline review comments (diff-anchored, `pulls/comments`) must reply
  threaded via `gh api repos/<owner>/<repo>/pulls/<pr>/comments/<comment-id>/replies -f
  body='...'` so the reply lands under the source thread, never a detached `pr comment`.
  Issue-level / review-level comments (no thread) →
  `gh pr comment <pr> -R <owner>/<repo> --body '...'`. Use the project's bot-identity wrapper for
  these writes when it has one; plain `gh` otherwise.
  Answering an inline finding with a detached issue comment orphans the reply from the thread
  the reviewer tracks: a routing error, not a style choice
  - [ ] **verify reply exists, on the surface it was posted to:** `<reply-id>` is the comment id
    the write returned (the `id` field of the `replies` response; the `#issuecomment-<id>` suffix
    of the URL `gh pr comment` prints). A write that returned no id failed. Inline threaded
    replies → `gh api --paginate "repos/<owner>/<repo>/pulls/<pr>/comments?per_page=100" --jq '.[] |
    select(.id == <reply-id> and .in_reply_to_id == <original-id> and .user.login == "<posting-identity>")'`;
    issue-level → `gh api --paginate "repos/<owner>/<repo>/issues/<pr>/comments?per_page=100"
    --jq '.[] | select(.id == <reply-id> and .user.login == "<posting-identity>" and (.body |
    contains("<!-- d5 finding="))) | .body'`. Without the reply id an earlier D5 reply by the same
    account (to another finding, or earlier in the same thread) passes a failed write; without the
    identity filter any existing comment does. Querying only
    issues/comments false-fails a correctly posted inline reply; so does dropping `--paginate`,
    since one page can miss your reply, the newest item (page size and order: [GitHub, About
    pagination](https://docs.github.com/en/rest/using-the-rest-api/using-pagination-in-the-rest-api#about-pagination))
- [ ] D6. Fix if VALID (fix now) → edit, `git add <specific-files>` (never `-A` or `.`),
  commit, pushing once per round rather than per finding: the round pushes once, after every VALID (fix now) finding in
  it has its D6 commit and every reviewer on the head has finished, since each push starts a full
  CI run and cancels the one in flight. D7 and D7.5 for every finding in the round wait for that
  push and the check below
  - [ ] **verify commit pushed, once per finding after the round's single push:** `REMOTE=$(bash "${CLAUDE_PLUGIN_ROOT}/skills/pull-request/scripts/resolve-remote.sh" --push --dir "<checkout>" '<branch>') &&
    git -C "<checkout>" fetch "$REMOTE" --end-of-options '<branch>' && git -C "<checkout>" merge-base --is-ancestor <fix-sha> FETCH_HEAD`.
    The head branch name comes from GitHub: substitute it only when it matches
    `^[A-Za-z0-9._/-]+$`, does not start with `-` and contains no `..`, and keep the single
    quotes; any other name reaches no command, so report it as data. Exit 0
    means the fix commit is on the PR branch as just fetched from the resolved push remote;
    non-zero means it is not. Resolve the push remote (the same resolver `push-branch.sh` pushed
    through), never a hardcoded `origin`: a triangular/fork checkout pushes elsewhere, so `origin`
    false-fails a successful push or verifies a same-named branch on the wrong repository. A
    reachability check after fetch (`FETCH_HEAD` is exactly what the resolved remote just served),
    never the branch-tip read (`commits?sha=<branch>&per_page=1` + `.[0]`), which any later push
    turns into a false "missing", and never a repository-scoped `commits/<fix-sha>` lookup alone,
    which answers "does this object exist anywhere in the repo?" and can pass when the commit was
    force-pushed off the PR branch
- [ ] D7. Post a follow-up reply citing the fix commit SHA
  - [ ] **verify follow-up reply posted, same surface routing as D5:** `<reply-id>` is the id
    the D7 write returned, as in D5. Inline thread → `gh api --paginate
    "repos/<owner>/<repo>/pulls/<pr>/comments?per_page=100" --jq '.[] | select(.id == <reply-id>
    and .in_reply_to_id == <original-id> and (.body | contains("<sha>")) and .user.login ==
    "<posting-identity>")'` (the D5 reply already matches `in_reply_to_id` alone); issue-level →
    `gh api --paginate "repos/<owner>/<repo>/issues/<pr>/comments?per_page=100" --jq '.[] |
    select(.id == <reply-id> and (.body | contains("<sha>")) and .user.login ==
    "<posting-identity>") | .body'`.
    Constrain on both the SHA and the posting identity, and never on `.[-1]`. `.[-1]` is wrong
    because on an unpaginated list it is the last item of one page, not the newest comment (page
    size and order: [GitHub, About pagination](https://docs.github.com/en/rest/using-the-rest-api/using-pagination-in-the-rest-api#about-pagination)). SHA alone is wrong because this is a control gate you act on: anyone else quoting the
    fix SHA, a reviewer or another bot, satisfies it, and the check reports your reply as posted
    when the write failed. `<posting-identity>` is the login you posted as (the bot-identity
    wrapper's account when the project has one, your own otherwise)
- [ ] D7.5. Resolve review thread. **Author- and classification-conditional, inline review
  comments only** (this section is the canonical policy). <!-- contract-restatement-begin: D7.5-thread-eligibility --> **Resolution is a thread-level act
  while dispositions are per-finding, so eligibility is a property of the whole thread:** every
  finding extracted from it per §2 must carry one of five recorded dispositions: `VALID (fix
  now)` with the fix pushed and cited (D6–D7); `VALID (fix now)` fixed in a linked PR, the
  separate PR D4.6's scope test sends an unrelated fix to, with the reply citing that PR;
  `VALID (defer)` grounded per D4.6 with the item id cited; `INCORRECT` with the
  counter-evidence posted; or `INTENTIONAL` with its reason posted in the D5 reply. One dispositioned finding does not make
  a multi-finding thread eligible. `UNCERTAIN` is never resolved. It escalates, and a single
  `UNCERTAIN` holds its whole thread open. Resolving early is not a cosmetic error: a resolved
  thread drops every comment it carries out of the readiness denominator
  (`babysit_classify.py::thread_is_open`), so a still-unaddressed finding inside it disappears
  from the classification gate and the PR can merge over it. This is what
  `${CLAUDE_PLUGIN_ROOT}/skills/babysit-prs/reference/safety-unattended.md`'s Never Do Automatically entry
  "Resolve any thread over a live, unaddressed finding" means operationally: *addressed* is one of
  those five records for every finding present, never the absence of one.
  <!-- contract-restatement-end: D7.5-thread-eligibility -->
  **What a tier may act on is bounded by its own
  tooling, and this list never overrides that.** A disposition making a thread eligible here does
  not by itself authorize a resolve the invoking tier's guards refuse (see the tier notes below).
  The author conditions apply in full; they narrow the eligible set, never widen it. Resolve
  only threads whose opening comment is authored by a
  bot reviewer that you addressed. Never resolve human-authored threads; the human resolves
  their own after verifying the fix. A user's request to resolve or close out such a thread
  does not change this: it approves the D5 reply citing the fix, and the thread stays open.
  Never resolve your own threads (any of your posting
  identities, the same self set as §1 step 1). Skip issue-level comments (no thread). **Thread
  author = login of the thread-opening comment** (replying into it does not change the author).
  (The `source-control:babysit-prs` worker and autopilot tiers resolve threads through that
  skill's guarded `source-control-babysit-resolve-thread` wrapper, which adds an
  `--allowed-owners` allowlist, bot-vs-human classification, and a JSON receipt, instead of the
  raw-GraphQL form below. Each tier sets its own resolve author-scope: the worker tier matches this
  bot-only rule; the autopilot tier deliberately extends to addressed human threads
  (`--include-human`), as documented in
  `${CLAUDE_PLUGIN_ROOT}/skills/babysit-prs/reference/safety-wrappers.md`.)
  **Bot detection is API-surface-specific:** resolution runs via GraphQL (the threadId fetch),
  where bot authors have `author.__typename == "Bot"` and `login` omits the `[bot]` suffix;
  REST surfaces show the suffix. When fetching the threadId, also select
  `author{__typename login}` to apply the conditional in one query
  - [ ] **verify thread resolved:** query the thread node via `gh api graphql`. `isResolved`
    must be `true`

<!-- contract-restatement-begin: D7.5-merge-authorization -->

**Who authorizes a resolution that ships no fix.** In a merge-capable tier, a `VALID (defer)`
resolution on a PR the same session intends to merge is not that session's call. The requirement
is a property, not one mechanism: the context adjudicating the deferral must not be the context
trying to merge. Where the invocation has an independent resolution dispatch, it goes there.
`${CLAUDE_PLUGIN_ROOT}/skills/babysit-prs/reference/independent-resolution.md` owns that contract,
and two invocations reach it: any `babysit-prs` run whose orchestrator can dispatch a fresh
subagent, and `babysit-loop`'s explicit `autopilot` + `--merge c3-this-run` widening
(`${CLAUDE_PLUGIN_ROOT}/skills/babysit-loop/reference/pre-escalation-dispatch.md`).
Where it has none, meaning no subagent tools or a bound the dispatch cannot cross, the session neither
resolves the thread nor merges on it: report the PR with
the grounded deferral named and leave the call to the user. Fail closed. A path with no
independent authorization available has no self-authorized route to merge over its own deferral.
Outside a merge-capable tier the classification stands alone, because nothing merges on it.

<!-- contract-restatement-end: D7.5-merge-authorization -->

**Non-outdated threads in an autonomous tier route the same way, for the same reason.** The
guarded resolver's `--autonomous` mode resolves only a thread GitHub reports `isOutdated`, the one
deterministic "addressed" signal it can check; otherwise the actor is, in the script's own words,
"signing its own permission slip" on the merge gate's zero-unresolved-threads predicate. Prose
fixes often satisfy a finding by rewriting elsewhere, leaving the anchored lines untouched and the
thread current, so a genuinely addressed finding is routinely non-outdated. That is no license to
widen the guard: **worker-side self-resolution stays
outdated-only, exactly as the script enforces.** A current bot thread whose finding is addressed
goes to the independent resolution dispatch, which verifies the D7.5 disposition (fix pushed and
cited, fix in a linked PR, deferral grounded per D4.6, or `INCORRECT` with counter-evidence) and
resolves it through the wrapper. Neither the merging worker nor the orchestrator that dispatches
the resolver resolves it; the orchestrator holds the merge decision. Where no independent dispatch
is reachable (the same limit as above), the identical fail-closed fallback applies: leave the
thread unresolved, do not merge, and report the PR with the addressed-but-unresolvable thread
named. An unreachable authorization is never a license to self-resolve. Never reach past the
wrapper to raw `resolveReviewThread`; that bypasses every guard the wrapper exists to apply, and
bulk loops over it are refused by design.

**"Done" means GitHub shows evidence.** A per-finding work item is addressed only when the
verification sub-step confirms the action landed on GitHub. Model memory of "I posted a reply"
or "I pushed the fix" is not evidence; compaction can lose it between iterations. Re-query the API.
