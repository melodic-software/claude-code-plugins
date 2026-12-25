---
bump: patch
---

### Fixed

- `block-github-post-content` no longer takes a file name in a Python script for posted text when the script only uses it in direct file-I/O calls (`open(p).read()`, `Path(p).read_text()`, `json.load(open(p))`); bound handles such as `with open(...) as f:` and `f = open(...)` stay refused. (#23889)
- `block-github-post-content` ignores a file that `cat` only shows on the terminal or sends to `/dev/null`. (#23889)
- `block-github-post-content` and `block-fix-request-post` check release notes and titles, the comment of a closed or reopened pull request or issue, and `gh pr new` and `gh issue new`. (#24077)
