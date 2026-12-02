# Action: `check-all`

**Usage:** `/harness-ops:known-issues check-all`

Check every registry issue against current GitHub status. Primary purpose: find issues resolved since last check, which is unblocked work needing follow-up.

## Batch backend and its scratch directory

`scripts/check-all.sh` re-checks every row in one pass. Its scratch directory is **keyed by project and is not guessable**, so ask the script for it rather than composing a path:

```bash
bash "<skill-dir>/scripts/check-all.sh" --print-output-dir
```

Write `registry-snapshot.tsv` (`number<TAB>repo<TAB>tracked_status`) into the directory it names, run the script with no arguments, then read `check-all-results.tsv` back from that same directory. The key is `lib/state-key.sh`'s `<repo-identity>/<worktree-discriminator>` under [`docs/contracts/plugin-data-report-keying/`](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-data-report-keying/README.md) rule 1: the registry is project-relative whenever `registry_dir` is set, so an unkeyed scratch directory hands one project the other's rows.

Exit `3` means GitHub rate-limited a lookup and the script sent no further requests: that row and every later one reads `RATE_LIMITED` in the results. Report those rows as unchecked, and re-run the whole script once the limit resets.

Files sitting directly under `check-all-output/` are unkeyed leftovers from the older layout. The script names them on stderr. Offer them to the operator as deletable; do not read them.

## Process

1. Read `registry.json`
2. For each tracked issue, check current status via `gh issue view <number> --repo <repo> --json state,title,closedAt,stateReason`
3. Compare current state and title to the tracked ones. A drifted title gets `update <number> --repo <repo> --title "<GitHub title>"`.
4. For each newly closed issue, record `--status closed --closedAt <GitHub closedAt> --stateReason <stateReason>`
   (`status` only accepts `open`/`closed`), then branch on `stateReason` (the results file's
   `state_reason` column). Only `COMPLETED` means the bug was fixed:
   - `COMPLETED`: re-categorize to `--category fixed`. From `blocked_work` and `affected_files`,
     propose a follow-up work item per action (file with the consumer's tracker, e.g.
     `gh issue create`, after user confirmation): "Update `<affected_file>`: issue #NNNNN
     (`<title>`) is now resolved. Remove workaround, update documentation, and implement/enable
     the previously blocked feature."
   - `DUPLICATE`: the bug is not fixed; keep the category. Find the issue it duplicates (the
     close event or comments), track it with `add` if it is not tracked, carrying over
     `affected_files`, `blocked_work` and `workaround`, and list it in `related`.
   - `NOT_PLANNED` or empty: the bug is not fixed and the workaround stays; keep the category.
     Propose no removal. Flag `affected_files` for the user to decide whether the workaround
     becomes permanent.
   - Present summary of what changed

## Output format

```markdown
## Registry Check: N issues checked

### Newly Fixed (closed as COMPLETED, action needed)

| # | Title | Resolved | Blocked Work | Follow-Up |
|---|-------|----------|--------------|-----------|
| #NNNNN | Title | Date | What was blocked | follow-up item filed |

### Closed, Not Fixed (DUPLICATE or NOT_PLANNED; workaround stays)

| # | Title | Reason | Closed | Next |
|---|-------|--------|--------|------|
| #NNNNN | Title | DUPLICATE of #MMMMM | Date | now tracking #MMMMM |

### Still Open

| # | Title | Category | Last Checked |
|---|-------|----------|--------------|
| #NNNNN | Title | blocking | YYYY-MM-DD |

### No Change

N issues unchanged since last check.
```
