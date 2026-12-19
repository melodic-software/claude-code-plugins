---
bump: patch
---

### Changed

- Reformatted the git hook scripts with `shfmt` as bash, so a commit that stages one of them (such as a merge of `main`) passes the shell formatting hook. Only the layout changes, and hook behavior is unchanged. A new test covers the pre-commit content check on an octopus merge.
