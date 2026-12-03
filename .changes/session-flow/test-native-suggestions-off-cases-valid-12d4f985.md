---
bump: patch
---

### Fixed

- check score history with Glob and Read, not shell probes

  trends runs chained cd, pwd -W and ls of the plugin data directory into
  one Bash call, which the eval sandbox denies. Slug discovery now runs
  `pwd -W 2>/dev/null || pwd` on its own, score files are found with Glob
  or Read, and the projects-directory fallback applies only when other
  project score files exist; lane files are loaded either way. The
  fallback resolves the config directory with transcript_sources.py
  local-config-dir, as retro does, and Globs for the current session's
  JSONL by its id, never a hard-coded ~/.claude.
