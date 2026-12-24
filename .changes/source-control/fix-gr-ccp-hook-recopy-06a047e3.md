---
bump: patch
---

### Changed

- Worktree cleanup skips a repository when `automation.json` on its default branch may declare a Workspace environment down command but cannot be read, and names the reason and the fix.
- A `pr-pipeline.yaml` outside the YAML subset, for the merge policy or the API limits, is reported with its line, the fix and what is not a fix. So is a `standards_repository` value that is not `owner/repo`.
- The commit convention file of a named standards repository is read only when git tracks it there.

### Fixed

- The worktree reaper reads operands after `--`, and sees an unfinished merge in a main checkout.
