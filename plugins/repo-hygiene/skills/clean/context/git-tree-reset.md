# The `tree` action: working-tree realignment

Full detail for the destructive `tree` action. SKILL.md §6 carries the headline; this file carries gates and script contract.

## Scope

**In:** single checkout realignment, meaning `git fetch origin`, `git reset --hard <upstream>`, `git clean -fdx` with default-preserve excludes, plus a reparse-point restore guard.

**Out:** git worktree directory removal (a worktree-management tool); branch deletion (the `git` action); dependency reinstall (the project's own bootstrap/setup, post-step only); stopping live processes. A live session's own tooling (MCP servers, telemetry collectors, build/test watchers) recreates ignored dirs and holds file locks, so a clean run cannot fully zero the tree while they run, and locked files surface as `Unremovable:`. For a truly pristine tree, close dev tooling first.

## Script

```bash
bash <skill-dir>/scripts/git-tree-reset.sh \
  [--dry-run] [--apply] [--force-default-branch] \
  [--include-deps] [--include-secrets] [--allow-unpushed]
```

Default: `--dry-run`. Output labels documented in script `--help`.

### Default-preserve + opt-in flags

`tree` preserves three protected classes by default (SSOT: `CLEAN_TREE_PRESERVE_*` in `scripts/lib/cleanup-paths.sh`). Detail + the junction-proofing rationale: `reference/cleanup-config.md` "tree".

| Flag | Effect |
| --- | --- |
| *(none)* | preserve secrets + runtime deps + skill data |
| `--include-deps` | also remove `node_modules/` / `.venv/` / `vendor/` (rebuildable) |
| `--include-secrets` | also remove `.env*` / `*.local.*` / IDE + cloud + codex config (unrecoverable) |
| `--allow-unpushed` | proceed when HEAD is ahead of upstream (discards unpushed commits) |

Skill data (`.claude/skills/*/data/`) is preserved unconditionally. No flag removes it.

### Gates (script-enforced)

- Upstream tracking branch required (`@{u}`). A configured-but-unresolvable upstream is a first-class gate: the remote-tracking ref is absent (e.g. a squash-merged branch whose remote was deleted and pruned) and `@{u}` degrades to the literal token, so the script skips the repo with `Blocked: upstream-unresolved (<remote>/<branch>)` before any destructive op and a literal `@{u}` can never reach `reset --hard` (exit 6).
- Blocks on default branch (`main`/`master`/resolved default) unless `--force-default-branch` (exit 3).
- Aborts when HEAD is ahead of upstream unless `--allow-unpushed` (exit 4), which prevents silent loss of unpushed commits.
- Aborts the apply if `reset --hard` fails (exit 5). `clean` and the restore guard never run, so a failed reset can never leave the tree cleaned but not reset (the reset itself may have partially modified tracked files, since `reset --hard` is not atomic).
- Aborts the apply if `git clean -fdx` genuinely fails (exit 7), meaning a non-zero clean exit whose cause is not locked/in-use files. The reset succeeded (its `AppliedReset:` line is still emitted); `clean` prints `AppliedClean: failed` instead of a success line, so the report can never claim a clean that errored. Locked/in-use files are the expected non-fatal case (see `Unremovable:` below) and are not a failure.
- Post-clean restore guard: any tracked file deleted via reparse-point traversal is restored from the index (`RestoredTracked:` count; safe because `reset --hard` ran first).
- Locked / in-use files git could not delete are reported (`Unremovable:`), not silently left.
- The apply fetch does not prompt. When the remote cannot be reached it prints `RemoteUnreachable: remote unreachable` and continues with the tracking ref already on disk. Limits on older git and HTTPS: [Networked git](git-branch-cleanup.md#networked-git).

### Agent gates (never script-bypassed)

- Always run `--dry-run` first; show preview to user (surface `PreserveDeps` / `PreserveSecrets` / `AheadCount`, and `PlannedCleanCount` when the preview is cut at 200 paths).
- [Confirmation gate](../SKILL.md#confirmation-gate) before `--apply` (interactive only); `--include-secrets` and `--allow-unpushed` each need their own explicit confirmation.
- Autonomous mode: abort; user re-invokes interactively.

## Relationship to the `git` action

| | `git` action | `tree` action |
| --- | --- | --- |
| Safety class | Write-safe metadata | Destructive working tree |
| `git clean` | No | Yes (`-fdx`) |
| `git reset --hard` | No | Yes |
| In `all` | Yes | **No** |

## Hook interaction

The session-scoped destructive guard (`scripts/destructive-guard.sh`) blocks bare `git clean -f` / `git reset --hard` while a clean run is open (the run marker), and denies `git-tree-reset.sh --apply`; after the confirmation gate, the user runs it themselves. On the Bash tool, hand them `! bash <absolute script path> … --apply`; on the PowerShell tool, hand them the resolved command with no `!` to run in their own PowerShell session, as the guard's block reason does. A dry-run is not blocked. Run the reset through the wrapper, not inline git commands: it runs those as subprocesses.
