---
bump: minor
---

### Changed

- The merge guard judges a backtick against the merge text it could hide: merge text that only `printf` or `echo` prints, or that a `--body`, `-b` or `--subject` value carries in single or double quotes, no longer blocks beside a live backtick, unless the command also runs a shell or a wrapper word such as `env`, `timeout` or `xargs`.

### Added

- The merge guard blocks a `gh pr merge --admin` into a base branch that uses a merge queue, and says to arm auto-merge instead.
- The merge guard blocks removing a hold label (`do-not-merge`, `needs-human`, `needs-session` and the other labels in `merge-hold-labels.json`) on its own. A `do-not-merge`, `needs-human` or `needs-session` lift runs only as one command that first passes its checks guard (`gh pr checks <N> ... | grep -qx true && gh pr edit <N> ... --remove-label <label>`), or, for `do-not-merge`, a merged-state check of the pull request the hold waited on. Any other hold, a label delete or rename, and a GraphQL, `curl` or PowerShell removal of a hold are blocked.
