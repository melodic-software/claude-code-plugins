---
bump: patch
---

### Fixed

- `block-no-verify` excuses a read-only command next to an interpreter only when every long option of `ls`, `du`, `grep`, `rg`, `diff` or `git` is on a list of options that print no text of their own. Options such as `diff --ifdef=TEXT` and shortened ones such as a cut-off `--format=TEXT` no longer pass.
