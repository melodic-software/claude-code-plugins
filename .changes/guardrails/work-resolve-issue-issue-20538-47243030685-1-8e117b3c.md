---
bump: patch
---

### Fixed

- The PreToolUse convention guard (`block-convention-violation.sh`) no longer refuses a heredoc commit whose subject opens the way git itself writes one: `Merge`, `fixup!`, `squash!` or `amend!` followed by a space, or `Revert` followed by a space and a double quote. It skips the same prefixes as the commit-msg git hook `commit-msg-convention.sh`, so a merge, revert or fixup commit written through a heredoc passes even when the guard sees no merge, rebase or other git operation in progress. A subject such as `Mergers and acquisitions` is still checked against `subject_pattern`.
