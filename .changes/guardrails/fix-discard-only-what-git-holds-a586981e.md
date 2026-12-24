---
bump: patch
---

### Fixed

- `block-dangerous-git` lets `git reset --hard`, `git checkout .`, `git restore .`, `git clean -f` and forced switches run when they lose nothing: it works out the folder the command runs in and asks git there. It still refuses when git holds no copy of a change, and now names the files. A question that git does not answer in time counts as a loss ([#24069](https://github.com/melodic-software/claude-code-plugins/issues/24069), [#23893](https://github.com/melodic-software/claude-code-plugins/issues/23893)).
- A repository under any temporary folder, `/var/tmp` included, may be reset and cleaned from a longer command, such as `cd /var/tmp/x && git checkout -q -- .`.
- `git reset --soft` passes for every target. `reset-soft-remote` stays an accepted, now unused, word in `block_dangerous_git_allow` ([#24039](https://github.com/melodic-software/claude-code-plugins/issues/24039)).
- `--pathspec-from-file` passes when the file lists plain paths, or when the same command filtered the list out of `git diff --name-only` or `git ls-files` ([#24038](https://github.com/melodic-software/claude-code-plugins/issues/24038)).
- `--force-with-lease=<ref>:<expect>` accepts a variable that is set once to a full commit id, a short id that names one commit, and `git rev-parse` of a commit that the local branch already contains ([#24035](https://github.com/melodic-software/claude-code-plugins/issues/24035)).
