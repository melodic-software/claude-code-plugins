---
bump: patch
---

### Fixed

- The `block-convention-violation` hook checks a `git -C <dir> commit` subject against the convention of the repository at `<dir>`, resolving a relative `-C` from the earlier ones as git does. Before, it always used the session directory's convention, so the wrong pattern blocked or allowed a commit to another repository. A commit with no `-C` still uses the session repository's convention. When one command holds several stdin-form commits, the first one takes the first heredoc subject even when it is not checked (its repository has no convention, it is an `--amend`, or a merge or rebase is in progress), so a later commit never judges that subject by its own repository's pattern.
