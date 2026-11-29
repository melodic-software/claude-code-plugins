---
bump: patch
---

### Changed

- The `pre-commit` comment lint reads its settings in one `comment-settings.sh --lint` run instead of three, and `comment-settings.sh` parses each layer file once instead of once per key. On a native Windows host the lint's settings read drops from about 24 s to under half a second; the settings, the lists and every stderr diagnostic are the same as before.
- `comment-settings.sh --lint [<dir>]` prints the key lines followed by the `comment_lint_exclude`, `comment_lint_keep_opening` and `comment_lint_allow` items, each list line as `<list key><TAB><item>`.
- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows.
