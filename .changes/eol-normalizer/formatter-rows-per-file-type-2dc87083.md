---
bump: minor
---

### Changed

- The normalizer runs from one `PostToolUse` row on exactly `Write|Edit|MultiEdit`, in place of the `PostToolBatch` row, so a `Read`, `Grep`, `Glob`, `Bash` or other tool call now starts no process, and each write starts one and is normalized right after it. Which files it normalizes, `eol_normalizer_enabled` and the rewrite itself are unchanged. Parallel writes to one file in a single batch can see a rewrite between them.
