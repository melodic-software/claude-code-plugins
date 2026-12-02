# batch-simplify: over several repositories

With no target form, the sweep covers this checkout, as it always has. A target form (`--repo`,
`--repos-from`, `--owner`, `--fleet`, `--skip`, or the same request in words) selects several
repositories, which resolve, count, fan out and merge as
[`<plugin-root>/reference/target-scope.md`](../../../reference/target-scope.md) "Target
forms", "Resolving repositories", "Fan-out" and "Merging findings" say. Strip the target-form
tokens with the flags, before the detection heuristic reads the scope, so `--repo <repo>` is never
read as the `repo` scope or a path. What differs here:

- **Repo mode only.** A target form runs with an explicit `repo` scope, which then runs in each
  repository. A time window, `branch`, or no scope token with a target form stops and names
  `repo`, since those scopes read one checkout's recent history and repo mode is never entered
  without being asked for. `in-place` with a target form stops too, since
  it names the session's current branch. A trailing path narrows each repository's sweep and
  resolves under its root; a repository where it does not exist is reported skipped.
- **One branch and one pull request per repository.** Each repository runs Phases 1 to 7 with its
  root anchored, one repository's writes at a time, as target-scope.md "Writes stay per
  repository" says: for a repository other than the session's own, in a worktree that
  repository's convention creates, never its main checkout. [context/repo-mode.md](repo-mode.md)
  "Delivery" applies inside each repository. The confirmation gate lists every repository's
  inventory and takes one answer per repository.
- **Run state per repository.** Each repository's checklist and repo-mode run state go in that
  repository's working-notes location, so a resume reads only its own groups.
- **One report.** Phase 8 merges the per-repository reports: one results table with a repository
  column, the remaining deferrals each carrying its repository, and the repositories that failed
  or were skipped with the reason.
