---
bump: patch
---

### Fixed

- `plugins`: update `context/scope-semantics.md`, `context/sync.md`, `scripts/verdict.jq`, and `scripts/render-report.jq` for Claude Code >= 2.1.337 (`2.1.337-078` and `2.1.339`): new shell installs activate in an open session without `/reload-plugins`, so install-only sync/audit runs omit the closing reload lines while updates, downgrades, and enables keep them (#21091, #21092).
