---
bump: patch
---

### Fixed

- Rules discovery (`lib/discover.sh`) inside a git work tree now reads `git ls-files` (tracked plus untracked, not ignored) instead of walking the whole tree with `find -L`, so gitignored directories and nested clones no longer add rules to `detect.sh`, `precompute.sh` or `glob-tools.sh`. Symlinked rule files and directories are still followed. Git submodules (gitlinks) are not entered, so rules inside a submodule are no longer discovered. Outside git, the walk prunes `.git` and `node_modules`.
- `scripts/detect.sh` computes every file's section, signal and hint facts in one `awk` run and every `FILE` line count in one `wc -l` run, instead of forking `wc` and two `awk` runs per file. The TSV output is byte-identical, and an explicit absolute path keeps its path. A repo-wide run on this repository dropped from about 5m44s to about 4.6s.
- `scripts/detect.sh` falls back to a `find` sweep only when git tracks no files at all. A repository that tracks code but no markdown now sweeps no markdown, instead of sweeping untracked markdown.
