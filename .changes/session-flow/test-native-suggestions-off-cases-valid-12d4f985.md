---
bump: patch
---

### Fixed

- check score history with Glob and Read, not shell probes

  trends runs chained cd, pwd -W and ls of the plugin data directory into
  one Bash call, which the eval sandbox denies. Slug discovery now runs
  `pwd -W 2>/dev/null || pwd` on its own, score files are found with Glob
  or Read, and the ~/.claude/projects fallback applies only when other
  project score files exist; lane files are loaded either way.

- give the trends slug command one safe form

  pwd -W fails on Linux and macOS, so "pwd and pwd -W in one call" could
  stop before the plain pwd ran. The path now comes from
  pwd -W 2>/dev/null || pwd. The projects-directory fallback now counts
  only project score files, and lane files load either way.
