---
bump: patch
---

### Changed

- Resolve `CLAUDE_CONFIG_DIR` in `worktree-discover.sh` and generalize standards checkout resolution in bundled `resolve-convention-pattern.sh` / `standards-checkout.sh`.
- Externalize repository-specific `carry_refuses` and `corpus_trigger_patterns` globs out of `source-control` production scripts into repository configuration (`config/pr-pipeline.yaml` and `config/source-control.yaml`), keeping only universal VCS/CI defaults in the plugin.
