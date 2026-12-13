---
bump: patch
---

### Fixed

- Rules discovery (`lib/discover.sh`) inside a git work tree now reads `git ls-files` (tracked plus untracked, not ignored) instead of walking the whole tree with `find -L`, so gitignored directories and nested clones no longer add rules to `detect.sh`, `precompute.sh` or `glob-tools.sh`. Symlinked rule files and directories are still followed. Outside git, the walk prunes `.git` and `node_modules`.
- `scripts/detect.sh` computes every file's facts in one `awk` run instead of forking `wc` and two `awk` runs per file, with byte-identical output. A repo-wide run on this repository dropped from about 5m44s to about 4.6s.
