---
bump: minor
---

### Changed

- The session formatter runs from two `PostToolUse` handlers on `Write|Edit`, gated by `if` fields `Edit(//**/*.go)` and `Write(//**/*.go)`, in place of the `PostToolBatch` row. A `Read`, `Grep`, `Glob` or `Bash` call, or an edit of any other file type, now starts no process; a `.go` edit starts one and is formatted right after it. `go_format_enabled`, the opt-in end-of-turn check and what a rewrite produces are unchanged. A legacy `MultiEdit` call is no longer formatted in session, and parallel edits to one file in a single batch can see a rewrite between them.
