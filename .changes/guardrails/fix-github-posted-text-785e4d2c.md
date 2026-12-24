---
bump: patch
---

### Fixed

- `block-github-post-content` no longer takes a file name in a Python script for posted text, when the script only opens that file. (#23889)
- `block-github-post-content` ignores a file that `cat` only shows on the terminal or sends to `/dev/null`. (#23889)
- `block-github-post-content` checks release notes and titles, the comment of a closed or reopened pull request or issue, and `gh pr new` and `gh issue new`. (#24077)
- The machine path checks allow the home folders of `node` and `vscode`, the fixed users of container images, as they allow that of `runner`. (#24078)
