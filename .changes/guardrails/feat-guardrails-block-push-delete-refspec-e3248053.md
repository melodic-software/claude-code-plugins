---
bump: minor
---

### Added

- `block-dangerous-git` now stops a `git push` refspec with an empty source (`git push origin :feature`), which deletes that ref on the remote; a lone `:` (the matching-branches push) and a dry run pass. An attended session asks, an unwatched one blocks, and the new `push-delete` token in `block_dangerous_git_allow` permits it. This replaces the `Bash(git push * :**)` permission ask rules, whose mid-pattern `:*` drew a Claude Code syntax warning when a desktop WSL `claude -p` session started.
