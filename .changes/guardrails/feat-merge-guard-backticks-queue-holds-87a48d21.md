---
bump: minor
---

### Changed

- The merge guard judges a backtick against the merge text it could hide: merge text that a top-level `printf` or `echo` prints, or that the `--body` or `-b` of one `gh pr` or `gh issue` comment, create, edit or review posts, in quotes, no longer blocks beside a live backtick when every other command in the call is a literal `echo`, `printf`, `cat`, `date`, `true` or `cd`. Any other command, an assignment, a redirect, an expansion such as `$name` or `$'...'`, a function or a loop keeps it blocked, and so does text inside a substitution or a pipe.
- The merge guard reads a removed label the way `gh` does, as a comma-separated value that may start with a line break or hold double quotes, so `--remove-label '"pr-verify-failed"'` is blocked too.
- The merge guard finds the `gh` group and subcommand past any flags written before them, as `gh` does, so `gh pr --squash=true merge 42`, `gh -R o/r pr merge 42` and `gh issue --remove-label do-not-merge edit 42` are judged as the plain form is. A leading flag whose arity it does not know is read both with and without a value, and a `gh pr` flag built from an expansion before the subcommand is blocked. A trailing `-R` with no value no longer hangs the guard.

### Added

- The merge guard blocks a `gh pr merge --admin` (or `--admin=<value>` other than a literal false) into a base branch that uses a merge queue, and says to arm auto-merge instead. Where only the REST rules read answers, which sees a ruleset's queue but not one branch protection requires, a base with no ruleset queue runs the `--admin` merge with a notice.
- The merge guard blocks removing a hold label (`do-not-merge`, `needs-human`, `needs-session` and the other labels in `merge-hold-labels.json`) on its own. A `do-not-merge`, `needs-human` or `needs-session` lift runs only as one command that first passes its checks guard (`gh pr checks <N> ... | grep -qx true && gh pr edit <N> ... --remove-label <label>`), or, for `do-not-merge`, a merged-state check of the pull request the hold waited on. Any other hold, a label delete or rename, and a GraphQL, `curl` or PowerShell removal of a pull request's hold are blocked. Each number a `gh issue edit` names is read to tell an issue from a pull request. A REST or `curl` removal of `needs-human` or `needs-session` whose issue-or-PR read fails is blocked, as is any such read under a rate limit.
- The merge guard blocks a command that clears or replaces the whole label set of an issue or pull request: REST `DELETE` or `PUT` on `issues/<N>/labels`, a `PATCH` or `POST` of `issues/<N>` with `labels` (`gh api` with a field, or `curl` with data, sends `POST` when no `-X` is given, and a `-f`, `-F`, `--field` or `--raw-field` joined to its value counts), GraphQL `clearLabelsFromLabelable`, and `updatePullRequest` or `updateIssue` with `labelIds`.
