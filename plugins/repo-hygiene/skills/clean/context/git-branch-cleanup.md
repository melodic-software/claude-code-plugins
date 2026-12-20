# The `git` action: branch audit + classification + deletion

Full detail for the `git` action's branch-audit half (§4.2–§4.7), plus the limits of its networked git calls. SKILL.md keeps the §4 framing, the §4.1 prune/gc step, and the branch-deletion safety rule; this file carries classification semantics, the report shape, and interactive deletion.

## Networked git

`git-prune.sh --apply`, `git-branch-audit.sh --remote`, and the `tree` fetch run git through `scripts/lib/git-noninteractive.sh`, which turns prompts off and keeps the configured ssh command. Two limits remain:

- The helper passes `-c credential.interactive=false`, which only newer git honors. On older git an HTTPS remote can still reach an askpass or credential-helper dialog.
  - **Pointer**: when a run on HTTPS opens a credential dialog, fetch [`credential.interactive`](https://git-scm.com/docs/git-config#Documentation/git-config.txt-credentialinteractive) and the [`credential.c` history](https://github.com/git/git/commits/master/credential.c) live and compare with `git --version`. **As of**: 2026-10-04 (first honored in git v2.47.0). **Recheck trigger**: the helper's minimum supported git rises to v2.47 or later, or git changes how `credential.interactive` is read.
- `ConnectTimeout=5` bounds only the ssh connection. An HTTPS remote that does not answer waits for the operating system's TCP connect timeout.

## 4.2–4.4 Collect branch facts (script)

Run the branch-audit script. Do not reimplement collection inline:

```bash
bash <skill-dir>/scripts/git-branch-audit.sh
```

**Output contract**: a leading PR-map status line, exactly one of `PRCount: <n>` or `PRDataUnavailable: <why>`, optionally followed by `PRDataTruncated: <why>`; then the main-checkout block, `MainCheckout:`, `MainCheckoutDirty:`, any `MainCheckoutOperation:` and `OperationInProgress:` lines (see 4.6); then per branch `Branch:`, `Tip:`, `Tier:`, `Age days:`, `PR:`, `Unpushed:`, `Loss:`, `Reason:`, `Landed: <proof>` (a landed branch only), `Family:` (a WORKTREE branch adds `Worktree: <path>`, the worktree that has it checked out); then the loss block, `LossBlock: <n> ...` through `LossBlockEnd: <n>` (always present, `0` when no branch loses work), with one `LossBranch:` per LOSSY branch followed by its `LossCommit:` lines; then exactly one of `TipCapture: <path>`, `TipCaptureError: <why>`, or `TipCaptureSkipped: <why>` (`--read-only`); trailing `Summary: protected=… worktree=… safe=… likely-safe=… lossy=… review=…`.

**Across repos.** `--repo DIR...`, `--repos-from FILE|-`, `--skip ENTRY` and `--skip-from FILE` (the selection `clean-batch.sh` takes) audit several repositories in one run, sequentially, deleting nothing. Each audited repo is a `Repo: <path>` block holding the output above, ended by `---`, with its own `TipCapture:` under its own common git dir. A repo that shares a git common dir with one already audited (a linked worktree, whose branches the first audit already lists) is a `Repo:` / `Outcome: skipped` block, so each repository is audited once, from the first-named worktree. A skip-listed repo, an unresolvable input (`Outcome: blocked`), or an audit that exits nonzero (`Outcome: failed`) is reported without stopping the rest, and `FleetSummary: repos=N audited=A skipped=S duplicate=D blocked=B failed=F` closes the run with exit 0. `--capture-file PATH` names one file, so with more than one repo it is a usage error (exit 2); each repo gets its default capture. With none of these flags the script audits the current repository and its output is unchanged. A branch or worktree audit across many repositories, including one outside the ghq root, is `/repo-fleet-hygiene:audit`. `--read-only` and `--remote` (below) work per repository and apply to each repo in a multi-repo run. Under `--remote`, a second clone of one `origin` (compared as in `clean-batch.md`) is a `Repo:` / `Outcome: skipped` block reading `skipped duplicate of <path>`, counted in `duplicate=`, because it would list the same remote branches. A local audit reads each clone's own branches and captures, so it audits every clone.

**Read-only.** `--read-only` leaves the repository as it found it: no tip capture (no file, no `.part`, no directory under the git common dir) and no object. The landed proof's squash step, which otherwise writes one unreferenced loose commit object per branch that reaches it, runs in a throwaway object directory (`GIT_OBJECT_DIRECTORY`, with the repository's objects as its alternate) removed on exit, and `MainCheckoutDirty:` reads the status without refreshing the index, so the verdicts match a normal run. If the throwaway directory cannot be created, the landed proof is skipped altogether: no branch gets a `Landed:` line, and one the chain left in REVIEW stays there. The audit prints `TipCaptureSkipped:` where it would print `TipCapture:`, and `git-branch-delete.sh` refuses (exit 3) without a capture, so a `--read-only` run can inform a decision but never feed a deletion; re-run without the flag to delete. It cannot combine with `--capture-file` (exit 2).

**Live remote audit.** `--remote` audits `origin`'s branches instead of the local ones, and writes no capture. The branch list and tips come from `git ls-remote --heads origin`, the live remote: remote-tracking refs go stale and omit branches never fetched, so a tracking ref is never read. Each branch other than the default and the protected patterns (reported `PROTECTED` without a lookup) is looked up with `gh pr list --repo <origin url> --state merged --head <branch> --json number,headRefOid`, so the PRs come from `origin`'s repository even when gh would resolve another for the directory (for example an `upstream` remote). `--remote-families` (under 4.5) reads the remote-tracking refs by family instead; the two are separate reports and cannot combine. Output: `RemoteBranches: <n>` (or `RemoteError: git ls-remote --heads origin failed (remote unreachable)` when the list could not be read), then per branch `RemoteBranch:`, `RemoteTip:`, `RemoteTier:`, `RemotePR:`, `RemoteReason:` and, on a drift, `RemoteAhead:`, then `RemoteSummary:`.

| `RemoteTier` | Meaning |
|--------------|---------|
| `MERGED` | The tip is a merged PR's `headRefOid`: the merged work is the whole branch |
| `MERGED-DRIFT` | A merged PR exists but the tip differs from every merged PR's head: commits landed on the branch after the merge, and deleting it loses them. `RemoteAhead:` counts commits past the newest merged PR's head, says `diverged` when that head is not an ancestor of the tip (the branch was rewritten after the merge), or says the count is not computable because an object is not fetched locally (the audit never fetches) |
| `NO-MERGED-PR` | `gh` answered and no merged PR has this branch as its head |
| `UNKNOWN` | `gh` or `jq` is absent, or the lookup failed: the branch is still listed with its live tip, and nothing is claimed about it |
| `PROTECTED` | The default branch or a protected pattern |

`MERGED-DRIFT` is the flag to act on: treat the branch as unmerged work, never as a leftover of a merged PR. This skill deletes no remote branch: report it to the operator.

**PR-map status line**, the trustworthiness of every PR-derived verdict below. `PRCount: 0` is a repository with no pull requests, which is a real and complete answer. `PRDataUnavailable:` is a repository whose pull requests could not be read at all (no `gh`, no `jq`, unauthenticated, no GitHub remote, unparsable output, or the map file could not be created): squash-merge detection never ran, priority 5 cannot fire, and a landed branch falls through to REVIEW. `PRDataTruncated:` means the returned count equaled the requested cap and rows may have been discarded, with the same effect for whichever branches are missing from the map. Surface either line in the confirmation gate; underneath one, the tier split is not complete evidence.

**`Loss:` line**, what a deletion would lose, measured as the commits on the branch reachable from no remote-tracking ref and no tag (`git rev-list <branch> --not --remotes --tags`). Values: `<n> commits only on this branch` (the branch is LOSSY); the same count with a trailing annotation (`PR open, stays REVIEW` or `PR merged; count unreliable after a squash, stays REVIEW`); `none (every commit is on a remote ref or a tag)`; `undetermined (<why>)` when the tip, `origin/<default>`, or the count itself is unavailable; `not assessed (<tier>)` for PROTECTED, WORKTREE, SAFE and LIKELY-SAFE, whose verdicts do not depend on it. Other local branches are deliberately not counted as a place the work persists: a sibling in the same deletion batch is not somewhere else.

**`Tip:` line and the tip capture.** Every branch carries its tip commit id as its own field, whatever its verdict: a verdict can be wrong in either direction, and the tip is what makes a wrongly deleted branch restorable. The same facts are written to a durable TSV, the **tip capture**, and its path is printed as `TipCapture:`. Path convention: `<git-common-dir>/repo-hygiene/branch-tips/<utc-stamp>-<pid>.tsv`, i.e. the main checkout's `.git/repo-hygiene/branch-tips/` even when the audit ran in a linked worktree (`--capture-file PATH` overrides). Columns: `branch`, `tip`, `tier`, `pr`, `upstream`, `ahead`, `behind`, `not_on_default`, `landed` (the `Landed:` proof, `-` when none), `captured_at`, with header lines naming the repository, its common dir, the default branch, and the restore command. The file is sealed only when every row landed; otherwise the audit prints `TipCaptureError:` and no path. **A `TipCaptureError:` means no deletion can proceed from this run**: fix the cause (or pass `--capture-file` to a writable location) and re-run the audit. After sealing a default capture, the audit removes default captures older than 30 days that have no `.deleted.tsv` ledger beside them and prints `TipCapturePruned: <n>`; a capture a deletion ran from, its ledger, and a `--capture-file` path are kept.

**`Unpushed:` line**, commits at risk of loss. With an upstream: `N ahead of <upstream>`. With no upstream: `no upstream, M commits not on origin/<default>` (or `no upstream (no origin/<default> to compare)` when the default branch is unfetched). Never-pushed local work is invisible to `@{upstream}`-based ahead reporting, so this line is the only signal that a no-upstream branch carries unmerged commits. Surface it before offering any deletion.

**Default branch resolution** (inside script): `origin/HEAD` symbolic ref → `gh repo view --json defaultBranchRef` → `main`.

**PR map** (inside script): single batched `gh pr list --state all --json headRefName,state,number,headRefOid`, not per-branch loops, via the shared `clean_pr_map` helper the stash audit also uses. The cap is a high explicit `--limit` (what the flag accepts and its default are in [`gh pr list` options](https://cli.github.com/manual/gh_pr_list#options)), and truncation is detected by comparing the returned count against that limit. Override the cap with `CLEAN_PR_LIST_LIMIT`, set to a positive count, never 0.

## 4.5 Classify each branch (tier algorithm)

The script applies rules in priority order (first match wins), then refines a REVIEW verdict into LOSSY when the loss is measured and positive (see the refinement below the table). Agent interprets output; do not duplicate the bash loop.

<!-- ai-slop-ignore-start: the priority-4 Reason cell quotes the string scripts/git-branch-audit.sh emits verbatim ("checked out in worktree — clean up the worktree first"); the table is wrapped because a marker between rows would break it -->
| Priority | Condition | Tier | Reason |
|----------|-----------|------|--------|
| 1 | Branch = current | PROTECTED | current branch |
| 2 | Branch = default | PROTECTED | default branch |
| 3 | Branch glob-matches protected pattern (see list below) | PROTECTED | protected pattern |
| 4 | Branch checked out in a linked worktree | WORKTREE | checked out in worktree — clean up the worktree first |
| 5 | `PR` = MERGED and local tip matches PR headRefOid | SAFE | PR merged |
| 5a | `PR` = MERGED, local tip differs from headRefOid, the headRefOid commit exists locally, and the tip is an ancestor of it | SAFE | PR merged (tip is an ancestor of the merged head) |
| 5b | `PR` = MERGED, local tip differs from headRefOid, and 5a does not hold | REVIEW | PR merged but branch has commits since merge |
| 6 | Branch in git `--merged` ancestry | SAFE | merged (non-squash) |
| 7 | `PR` = CLOSED | REVIEW | PR closed without merge |
| 8 | Upstream gone (`: gone]` in `branch -vv`) | LIKELY-SAFE | upstream deleted |
| 8b | A REVIEW fallback below would apply, PR is not MERGED, CLOSED or OPEN, the branch has no merge commit, and `git cherry origin/<default> <branch>` prints only `-` lines | LIKELY-SAFE | landed by patch-id (git cherry) |
| 8c | As 8b, and the branch's tree is the tree of origin/default | LIKELY-SAFE | landed as identical content (tree equals `origin/<default>`) |
| 8d | As 8b, and the branch's whole diff from its merge-base, re-committed as one unreferenced commit, has its patch-id on origin/default | LIKELY-SAFE | landed as a squash (tree patch-id) |
| 9 | No upstream, M commits not on origin/default | REVIEW | no upstream, M commits not on `origin/<default>` |
| 10 | Age > 90 days | REVIEW | stale |
| 11 | No PR, no tracking, not merged | REVIEW | orphaned |
<!-- ai-slop-ignore-end -->

**Landed proof (rows 8b to 8d).** They run in that order, only when `origin/<default>` and the branch tip resolve, the branch has a net diff from its merge-base, and the PR map does not say MERGED, CLOSED or OPEN (a CLOSED or OPEN PR is a claim a patch-id match does not answer). They are pure git and need no PR data. Row 8b is skipped for a branch holding a merge commit, so a merge's own conflict resolution never rides on a per-commit proof; rows 8c and 8d, which compare the whole tree, decide instead (what `git cherry` compares is in [git-cherry: Description](https://git-scm.com/docs/git-cherry#_description)). A proof makes the branch LIKELY-SAFE, never SAFE, and adds a `Landed:` line naming it, recorded in the capture's `landed` column; any failed or missing signal keeps the REVIEW fallback. Because a landed branch leaves REVIEW, the LOSSY refinement never sees it. The audit still deletes nothing and moves no ref, but row 8d writes one loose commit object per branch that reaches it (referenced by nothing; `git gc` prunes it), and rows 8b and 8d each run a `git cherry`, which patch-ids every commit on `origin/<default>` since the merge-base: up to two per REVIEW branch, slow for an old branch in a large repository and multiplied across a fleet.

Stale threshold: 90 days (`CLEAN_STALE_BRANCH_DAYS` in `cleanup-paths.sh`). Branch can match multiple REVIEW reasons. List all in report.

**LOSSY refinement (after the table).** A REVIEW verdict becomes LOSSY, "deletable, and deleting it loses work", when every condition below holds; the `Reason:` keeps the chain's text and the `Loss:` line carries the count. The boundary is a conjunction of checkable facts, not a judgment:

| Condition | If it fails |
|-----------|-------------|
| The chain above said REVIEW | SAFE / LIKELY-SAFE / PROTECTED / WORKTREE keep their verdict; `Loss: not assessed` |
| The tip resolved | REVIEW, `Loss: undetermined (tip unresolved)` |
| `origin/<default>` exists locally, so "landed" can be evaluated | REVIEW, `Loss: undetermined (no origin/<default> to compare against)` |
| `git rev-list <branch> --not --remotes --tags` succeeded | REVIEW, `Loss: undetermined (could not count ...)` |
| That count is positive | REVIEW, `Loss: none (...)` (the work exists on a remote ref or a tag; nothing is lost, but nothing says it landed either) |
| The PR state is not MERGED | REVIEW (priority 5b): a squash lands the work under a new SHA, so the count overstates the loss; annotated |
| The PR state is not OPEN | REVIEW: an open PR is an active claim on the branch; annotated |

Every missing or failed signal therefore lands in REVIEW, never in LOSSY and never in SAFE: doubt about the loss is resolved toward the verdict that asks more of the operator. The other direction is closed by construction, since SAFE and LIKELY-SAFE are never re-examined here and the refinement only ever moves a branch from REVIEW to LOSSY. A PR map that is unavailable (no `gh`) does not withhold the tier: the loss is a git fact and the block still names it; only the MERGED and OPEN demotions cannot fire, so under `PRDataUnavailable:` treat the block's branches as possibly carrying an open PR.

**WORKTREE tier (priority 4).** A branch checked out in a linked worktree is a real cleanup candidate (it may be merged or gone), but `git branch -d` on it fails or, forced, breaks the worktree. It is therefore its own bucket, distinct from PROTECTED: never offer it for deletion here, and never remove the worktree from this skill. Invoke `/source-control:worktree cleanup --dry-run` (if the `source-control` plugin is enabled; otherwise name the worktree paths and say once that the `source-control` plugin would plan their removal), show its plan, and let that skill own any removal; then re-run this audit, which reclassifies the branch on its merge/PR state. The `Worktree:` line names the checkout so the plan's entry for that branch can be matched. A branch blocked because its **canonical clone** is off the default branch is a different case: `/repo-fleet-hygiene:sync` fixes it. Present that command to the user; do not invoke it. Priority 4 sits below the protected checks so a `release/*` or default branch that also happens to be checked out stays PROTECTED.

**No-upstream class (priority 9).** A never-pushed branch with commits not on `origin/<default>` is unmerged local work; it ranks above the generic stale/orphaned REVIEW reasons so the unpushed-commit count is the headline. Never SAFE or LIKELY-SAFE: with a measured positive loss it is LOSSY and appears in the loss block with its own confirmation; otherwise it stays REVIEW.

**Protected branch patterns (priority 3):** exact names and globs that must never be offered for deletion, namely `main`, `master`, `develop`, `release/*`, `hotfix/*`. Matched via bash `case` in `clean_branch_matches_protected_pattern`. Extend with repo-specific long-lived branches if needed (e.g. `staging`, `production`, `deploy/*`).

**Squash-merge handling:** priority 6 is not relied on for a squash-merged branch (what `git branch --merged` tests is in [git-branch `--merged`](https://git-scm.com/docs/git-branch#Documentation/git-branch.txt---mergedcommit)). `gh pr list` (priority 5) detects a squash-merged branch via PR state. Without a PR map (unavailable or truncated), the cherry step proves landing instead: a rebase or cherry-pick merge shows as `git cherry` finding every commit's patch-id on `origin/<default>` (row 8b), work that landed as differently split commits shows as the branch's tree being `origin/<default>`'s tree (row 8c), and a squash merge shows as the branch's combined diff finding its patch-id there (row 8d). Each yields LIKELY-SAFE with a `Landed:` line. A squash whose combined diff differs from the branch's (conflict resolution, edits on the base, a merge-from-base folded in) matches none of them and stays in REVIEW, so the `PRDataUnavailable:` and `PRDataTruncated:` lines still matter: surface them, because under either line the REVIEW split can hold landed branches the proof could not match.

A merged PR whose head the local branch has moved off (priority 5a and 5b) is settled by ancestry: when the PR's `headRefOid` commit exists in this clone and the local tip is an ancestor of it, every local commit was in the merged PR, so the branch is SAFE (5a). When the commit is absent (never fetched, or pruned) or the tip is not an ancestor of it, nothing shows the merged PR carried every local commit and the branch stays REVIEW (5b). The 5a row is recorded in the capture as `#<n> MERGED (tip drift)`, the merged-PR form `git-branch-delete.sh` already treats as a force delete.

**`Family:` line**, where the branch name says the branch came from. It is information for the report and never changes a tier, a loss count, or a deletion rule.

| Family | Branch name | Source | Owner | Retention (remote mode) |
|--------|-------------|--------|-------|-------------------------|
| `agent` | `agent-` followed by hex digits only | Claude Code subagent worktrees; `worktree-create.sh` uses the harness name as the branch | `/source-control:worktree cleanup` | no window; released once no worktree has it checked out |
| `claude` | `claude/*` | Claude Code cloud sessions (on the web, routine runs) | the session that pushed it | 30 days (`CLEAN_RETENTION_CLAUDE_DAYS`) |
| `plan` | `plan/*` | named by hand | whoever named it | 90 days (`CLEAN_RETENTION_PLAN_DAYS`) |
| `stranded` | `stranded/*` | named by hand | whoever named it | 30 days (`CLEAN_RETENTION_STRANDED_DAYS`) |
| `pre-wipe` | `pre-wipe/*` | ad hoc safety pushes made before a reimage | whoever pushed it | 30 days (`CLEAN_RETENTION_PREWIPE_DAYS`) |
| `none` | anything else | no known source | not decided by family | none (`n/a`) |

- **Pointer**: the `claude/` prefix for routine runs is in
  [Repositories and branch permissions](https://code.claude.com/docs/en/routines#repositories-and-branch-permissions);
  the on-the-web half rests on branches observed on remotes. **As of**: 2026-10-11. **Recheck
  trigger**: that section changes the prefix or is renamed, or a `claude/*` branch turns up with
  another origin.

The `Retention` column is read only by the remote mode below; the local audit still reads the family for information alone.

### Remote mode: `git-branch-audit.sh --remote-families`

Reports `refs/remotes/origin/*` as last fetched (no fetch is run), skipping `origin/HEAD`, the default branch and the protected patterns. Per branch it prints the family, the PR-map state, `Landed:` and a `Retention:` verdict.

- **Landed:** a merged PR on the branch whose `headRefOid` is the tip, or has the tip as an ancestor. Commits pushed after the merge are not landed. Without the PR map (`PRDataUnavailable:`) no branch reads as landed.
- **Retention:** the family rule releases a branch when its tip is older than the window (committer date), or, for `agent`, when no worktree has it checked out. A released branch is `CANDIDATE` when it landed or another ref holds its tip, `KEEP-UNIQUE` when it did not land and no other ref holds the tip, and `KEEP-UNDETERMINED` when that check failed or the PR map is incomplete (`PRDataUnavailable:` or `PRDataTruncated:`), since an open PR cannot then be ruled out. `RemoteSummary:` totals the verdicts and `Families:` counts branches per family. An open PR, a checked-out worktree or a tip inside its window is `KEEP`; family `none` is always `n/a`, whatever its PR state.
- **Report only.** The mode writes no `TipCapture:` and gives `git-branch-delete.sh` nothing to act on. Remote deletion is out of scope: `TipCapture` and `git-branch-delete.sh` stay local-only, and a `CANDIDATE` is a report line for the owner named in the table.

## 4.6 Present report

**Main checkout block.** `MainCheckout:` names the checkout the audit runs from (a branch, or `detached at <short sha>`), which is a linked worktree when the audit runs from one, and `MainCheckoutDirty:` is the `git status --porcelain --untracked-files=all` line count, one per file inside an untracked directory; state both in the report header. Detached and dirty state are reported and change no verdict. Each merge, rebase, cherry-pick, revert or bisect in progress (`MERGE_HEAD`, `rebase-merge`, `rebase-apply`, `CHERRY_PICK_HEAD`, `REVERT_HEAD`, `BISECT_LOG`, resolved with `git rev-parse --git-path` so a linked worktree reads its own state) prints `MainCheckoutOperation: <name> <path>`, then `OperationInProgress: <path>`. While one is in progress the checkout is mid-change, so SAFE, LIKELY-SAFE and LOSSY branches are all reported as REVIEW with the reason `operation in progress: <path>`, and `git-branch-delete.sh` refuses the whole batch with the same text. An operation in another worktree is not detected, and a worktree mid-rebase reads as detached, so its branch is not in the WORKTREE tier. Tell the user to finish or abort the operation and re-run the audit; offer no deletion meanwhile.

Map script output to a table:

```markdown
## Branch Audit

| Branch | Tier | Age | PR | Unpushed | Loss | Reason | Family |
|--------|------|-----|----|----------|------|--------|--------|
| main | PROTECTED | 0d | none | 0 ahead of origin/<default> | not assessed | default branch | none |
| feat/parked | WORKTREE | 3d | none | 0 ahead of origin/feat/parked | not assessed | checked out in worktree, clean up the worktree first | none |
| feat/old-thing | SAFE | 45d | #123 MERGED | 0 ahead of origin/feat/old-thing | not assessed | PR merged | none |
| refactor/x | LIKELY-SAFE | 12d | none | no upstream (no origin/<default> to compare) | not assessed | upstream gone | none |
| feat/rebased | LIKELY-SAFE | 20d | none | no upstream, 3 commits not on origin/<default> | not assessed | landed by patch-id (git cherry) | none |
| draft/local | LOSSY | 4d | none | no upstream, 5 commits not on origin/<default> | 5 commits only on this branch | no upstream, 5 commits not on origin/<default> | none |
| experiment | REVIEW | 120d | none | 0 ahead of origin/experiment | none | stale (120d), orphaned | none |

**Summary:** N protected, W worktree, M safe, P likely-safe, L lossy, Q review
**Deletion candidates (M+P):** <SAFE + LIKELY-SAFE branches only, never WORKTREE, LOSSY or REVIEW>
**Worktree cleanup first:** <WORKTREE branches with their `Worktree:` paths; run `/source-control:worktree cleanup --dry-run` when the `source-control` plugin is enabled, else name the paths for the user to remove and say once that the `source-control` plugin would plan their removal, then re-audit>
```

Then, as its own section and immediately before the confirmation question, the loss block. Render the script's `LossBranch:` and `LossCommit:` lines for each LOSSY branch, not a summary of them:

```markdown
## Deleting these loses work (L branches, own decision)

- **draft/local** loses 5 commits that exist on no remote ref and no tag (no upstream, 5 commits not on origin/<default>), tip <sha>
  - <sha7> <subject>
  - ... (and K more, when the block capped the listing)
```

The block must appear even when the table already shows the tier: a column value is not a decision surface, because a prose flag beside a binary verdict is easy to skim past when confirming deletion. When the block is empty (`LossBlock: 0`), say so in one line rather than omitting the section.

## 4.7 Interactive deletion

If SAFE or LIKELY-SAFE branches exist, present options via the [confirmation gate](../SKILL.md#confirmation-gate):

- "Delete all SAFE branches"
- "Delete SAFE + LIKELY-SAFE"
- "Skip (audit only)": no deletion

None of those answers covers a LOSSY branch. If the loss block is non-empty, ask about it **separately**, after the loss block has been shown and after the question above has been answered, naming the branches and what each loses:

- "Also delete the L lossy branches, losing the commits listed above"
- "Keep them"

An answer to the first question is never carried over to the second, and a general "delete everything" is not an answer to either. Hand the LOSSY set to the user as its own `git-branch-delete.sh` batch with `--accept-loss`, to run with `!`; the script refuses a batch that contains a LOSSY branch without that flag, and `--force-review` does not stand in for it.

**Deletion is one repo, one gate, even after a multi-repo audit.** `git-branch-delete.sh` takes no repo argument: it resolves the repository from the working directory (`git rev-parse --show-toplevel`) and refuses the whole batch (exit 3) when the capture's `# common_dir:` is missing, `unknown`, or another repository's. So `cd` into the audited repo (any of its worktrees) and pass the `TipCapture:` path from that repo's `Repo:` block; run the dry-run, the confirmation, and the `--apply` once per repo. A capture from another repo in the fleet is refused, not applied.

**Every deletion goes through the deletion script, never a bare `git branch -d`/`-D`.** The script is the enforcement point for tip capture: it refuses the whole batch (exit 3, nothing deleted) unless it is given the audit's `TipCapture:` file, every branch in the batch has a row in it, and every captured tip still equals the branch's current tip. Dry-run first, with exactly the set the user is about to confirm:

```bash
bash <skill-dir>/scripts/git-branch-delete.sh --capture <TipCapture path> --dry-run <branch>...
```

Show the `Planned:` lines (branch, tip, tier, and whether it is a safe delete, admitted only because the tip is merged into `origin/<default>`, or a force delete) in the confirmation. After the user confirms that exact set, hand them this command, fully resolved, to run themselves with the `!` prefix; the session-scoped destructive guard denies its `--apply` form from the session:

```bash
! bash <skill-dir>/scripts/git-branch-delete.sh --capture <TipCapture path> --apply <branch>...
```

Per branch the script, in this order, re-checks the tip against the capture, pins it under `refs/repo-hygiene/deleted/<branch>` (so a later `gc` cannot prune the commits the record points at), appends the deletion to the ledger `<capture>.deleted.tsv` (beside the capture's real file, symlinks resolved), and only then deletes, with `git update-ref -d refs/heads/<branch> <captured tip>`: an atomic compare-and-delete inside git's ref lock, which refuses when the tip is no longer the captured one. The re-check closes the window between the batch check and the pin; the conditional delete closes the window between the pin and the delete, which a plain `git branch -D` leaves open. A SAFE-by-ancestry branch is a safe delete, admitted at the batch check only when its tip is merged into `origin/<default>` (the check `git branch -d` would have made). A SAFE row is a force delete only when its captured `pr` matches the audit's exact merged-PR format (`#<n> MERGED` or `#<n> MERGED (tip drift)`): a squash merge changes the SHA, so the ancestry check would refuse a branch whose merge `gh pr list` already confirmed, but both `tier` and `pr` are untrusted capture text, so a `pr` that merely contains the substring MERGED still takes the ancestry check. LIKELY-SAFE is a force delete. A capture whose `# common_dir:` is missing or the literal `unknown` is refused: that field is the only check that the capture describes this repository, so an unresolved value is a refusal, not a skipped check. A failure in any step before the delete aborts the batch there (exit 1): branches already deleted keep their pin and ledger row, the failing branch and everything after it are untouched, and the `Summary:` line counts each. A delete refused because the tip moved also aborts the batch: the branch stays at its new tip, its pin stays (harmless; it records the tip the audit saw), and the ledger gains a `# not deleted:` note. A refusal (a branch whose tip moved since the audit, a branch with no captured tip, a captured non-LOSSY row whose commits now exist on no remote ref and no tag (unless it is LIKELY-SAFE with a recorded `Landed` proof that still holds when the script runs it again), a SAFE-by-ancestry row whose tip is not merged, a foreign, unreadable, or unresolved-`common_dir` capture) stops the batch before the first deletion; re-run the audit for a fresh capture rather than deleting against a stale identifier. LOSSY branches need `--accept-loss`, and only after the user has confirmed the loss block as its own decision (the dry-run's `Planned:` line for a LOSSY branch restates the live count: `(LOSSY, force delete, loses N commits only on this branch)`); REVIEW branches need `--force-review`, and only after the user has confirmed the loss named in their `Unpushed:`/`Reason:` lines; neither flag admits the other tier. PROTECTED and WORKTREE branches are never deletable here.

The script reports one line per branch:

```text
Deleted: feat/old-thing <tip> (was SAFE) restore: git branch feat/old-thing <tip>
Aborted: some-branch (tip moved between pin and delete: captured <tip>, now <sha>; branch left intact, pin refs/repo-hygiene/deleted/some-branch still records <tip>)
Summary: planned=N refused=0 deleted=N failed=0 aborted=1 untouched=U
Restore: git branch <branch> <tip> (tips in <capture> and <ledger>; pinned under refs/repo-hygiene/deleted/<branch>)
```

Relay the `Restore:` line to the user verbatim after every deletion batch.

After deletion, offer the §4.1 prune to clear orphaned worktree metadata and compact loose objects: run `bash <skill-dir>/scripts/git-prune.sh --dry-run`, then, after the [confirmation gate](../SKILL.md#confirmation-gate), the user runs `! bash <skill-dir>/scripts/git-prune.sh --apply`. The pinned refs keep every deleted tip reachable through that step.

## 4.8 Restore a deleted branch

Everything needed is in the repository's main `.git`, so recovery needs no memory of how the run was invoked:

1. Find the tip. Newest capture and ledger: `ls -t .git/repo-hygiene/branch-tips/` (the ledger `<stamp>.deleted.tsv` lists only branches actually deleted; the capture `<stamp>.tsv` lists every branch the audit saw, deleted or not). Or read the pin directly: `git rev-parse refs/repo-hygiene/deleted/<branch>`.
2. Recreate the branch: `git branch <branch> <tip>` (or `git branch <branch> refs/repo-hygiene/deleted/<branch>`).
3. Optionally drop the pin once the branch is back or is no longer wanted: `git update-ref -d refs/repo-hygiene/deleted/<branch>`. Pins are never removed by this skill; `git for-each-ref refs/repo-hygiene/deleted/` lists them. A pin keeps its commits out of `gc`, so dropping pins is how that space is eventually reclaimed.

A branch deleted, recreated under the same name, and deleted again overwrites its pin; the earlier tip stays in the earlier capture and ledger but is no longer protected from `gc`.
