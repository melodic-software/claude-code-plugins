---
bump: minor
---

### Changed

- The merge guard judges a backtick against the merge text it could hide: merge text that a top-level `printf` or `echo` prints, or that a `--body`, `-b` or `--subject` value of a `gh pr` or `gh issue` comment, create, edit, merge or review carries in single or double quotes, no longer blocks beside a live backtick. The command must run no shell or wrapper word such as `env`, `timeout` or `xargs`, and text printed inside a substitution, a function, a redirected command or the left side of a pipe, or in a command that could read `$_` (one that names it, uses `${!name}` or a `${name@...}` transform, runs `set`, `shopt`, `compgen` or any declaration builtin however quoted, or builds a command word from an expansion), still blocks, and so does a body or subject when any other word in the command, behind any wrapper or path, names `gh`, `curl`, `wget`, `xh`, `http`, `https`, `git` or `hub` and so could read it back from GitHub.

### Added

- The merge guard blocks a `gh pr merge --admin` (or `--admin=<value>` other than a literal false) into a base branch that uses a merge queue, and says to arm auto-merge instead. Where only the REST rules read answers, which sees a ruleset's queue but not one branch protection requires, a base with no ruleset queue runs the `--admin` merge with a notice.
- The merge guard blocks removing a hold label (`do-not-merge`, `needs-human`, `needs-session` and the other labels in `merge-hold-labels.json`) on its own. A `do-not-merge`, `needs-human` or `needs-session` lift runs only as one command that first passes its checks guard (`gh pr checks <N> ... | grep -qx true && gh pr edit <N> ... --remove-label <label>`), or, for `do-not-merge`, a merged-state check of the pull request the hold waited on. Any other hold, a label delete or rename, and a GraphQL, `curl` or PowerShell removal of a pull request's hold are blocked. Each number a `gh issue edit` names is read to tell an issue from a pull request. A REST or `curl` removal of `needs-human` or `needs-session` whose issue-or-PR read fails is blocked, as is any such read under a rate limit.
- The merge guard blocks a command that clears or replaces the whole label set of an issue or pull request: REST `DELETE` or `PUT` on `issues/<N>/labels`, a `PATCH` or `POST` of `issues/<N>` with `labels` (`gh api` with a field, or `curl` with data, sends `POST` when no `-X` is given, and a `-f`, `-F`, `--field` or `--raw-field` joined to its value counts), GraphQL `clearLabelsFromLabelable`, and `updatePullRequest` or `updateIssue` with `labelIds`.
