---
bump: patch
---

### Changed

- Shared `hook-utils.sh` synced: when shfmt cannot parse text a guard lifted out of a command, the refusal now says to write prose or file content with the Write tool instead of a heredoc or a program's string literal, ahead of fixing the syntax.
