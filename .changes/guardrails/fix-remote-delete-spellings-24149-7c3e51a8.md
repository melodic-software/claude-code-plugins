---
bump: minor
---

### Changed

- `block-dangerous-git` lets `git push <remote> :<branch>` run like `git push <remote> --delete <branch>`, also with several branches in one push. The portable Node core now lets both spellings pass too. A forced push in the same command is still refused, and `push-delete` in `block_dangerous_git_allow` is still accepted ([#24149](https://github.com/melodic-software/claude-code-plugins/issues/24149)).
