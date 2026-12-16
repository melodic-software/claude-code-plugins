---
bump: patch
---

### Fixed

- `plugins`: record `cli_version` in `sync-run.sh` digests (`digest-contract.json`), gate install-only reload suppression on Claude Code >= 2.1.337 in `scripts/verdict.jq` (keeping conservative reload guidance on older/unknown CLIs and never requesting a reload for disabled-by-default installs alone), and update `context/scope-semantics.md`, `context/sync.md`, and `scripts/render-report.jq` with live upstream pointers (#21091, #21092).
