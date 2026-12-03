---
bump: minor
---

### Changed

- The session formatter runs from twenty `PostToolUse` handlers on `Write|Edit`, one per tool and Biome extension, each gated by an `if` such as `Edit(//**/*.ts)`, in place of the `PostToolBatch` row. A `Read`, `Grep`, `Glob` or `Bash` call, or an edit of any other file type, now starts no process; an edit of a covered file starts one and is formatted right after it. `javascript_format_enabled`, the other options and what a rewrite produces are unchanged. A legacy `MultiEdit` call is no longer formatted in session, and parallel edits to one file in a single batch can see a rewrite between them.
