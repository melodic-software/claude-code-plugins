---
bump: patch
---

### Fixed

- The PreToolUse convention guard (`block-convention-violation.sh`) no longer refuses a heredoc commit whose subject opens the way git itself writes one: `Merge`, `fixup!`, `squash!` or `amend!` followed by a space, or `Revert` or `Reapply` followed by a space and a double quote. It skips the same prefixes as the commit-msg git hook `commit-msg-convention.sh`, which now skips `Reapply "` too, the subject git 2.43 and later writes when it reverts a revert. So a merge, revert or fixup commit written through a heredoc passes even when the guard sees no merge, rebase or other git operation in progress. The guard skips only when the command holds a single heredoc, so an earlier heredoc's first line cannot excuse the commit's own subject, and it reads a `<<-` heredoc's subject without the leading tabs the shell strips. A subject such as `Mergers and acquisitions` is still checked against `subject_pattern`.
