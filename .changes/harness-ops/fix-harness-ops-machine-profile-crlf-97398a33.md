---
bump: patch
---

### Fixed

- `machine-profile` gives the same profile on Windows Git Bash as on Linux when jq writes CRLF line endings, as the winget jq build does. Before, the trailing carriage return reached every value read from jq output: the git include path carried it, so the include file read as absent; a package prerequisite lost its plugin data directory source; and `apply` reported every machine option as a per-domain conflict.
- `machine-profile` records `worktree_root` from the global `worktreeroot.path` git config key when it is set, instead of always leaving it unexamined.
