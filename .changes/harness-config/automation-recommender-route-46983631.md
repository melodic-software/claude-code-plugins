---
bump: patch
---

### Changed

- `audit-automation-gaps`: a new Boundary section routes a first pass on a repository with no Claude Code setup yet to `/claude-code-setup:claude-automation-recommender` (if enabled); this skill keeps its REJECT-default verdicts and `--implement`.
