---
bump: patch
---

### Fixed

- check score history with Glob and Read, not shell probes

  trends runs chained cd, pwd -W and ls of the plugin data directory into
  one Bash call, which the eval sandbox denies. Slug discovery now runs
  pwd on its own, score files are found with Glob or Read, and the
  ~/.claude/projects fallback applies only when other score files exist.
