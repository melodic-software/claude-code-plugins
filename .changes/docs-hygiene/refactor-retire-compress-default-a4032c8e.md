---
bump: major
---

### Removed

- `/docs-hygiene:compress`: the default compression action and the `audit` action, with their options, scripts, lint gate and caveman pairing. In the largest recorded run, 87 of 92 compressor runs were reverted and one change of 8 bytes shipped. Only `compare <ORIG_DIR> <NEW_DIR> [REASONS]` remains. To shorten a file, use `/writing:be-concise` (text people read) or `/docs-hygiene:write-for-agents` (text agents load).
- The `compress_articles` and `compress_revert_below_pct` settings, as install options and as keys of `docs/conventions/docs-hygiene.yaml`. A key left in the file does nothing, and `/docs-hygiene:setup check` warns about it.
- The `claude` and `jq` prerequisites, which only the retired actions used.

### Changed

- `/docs-hygiene:setup apply` writes `verification=<level>` only.
- `/docs-hygiene:audit-noise` and `/docs-hygiene:audit-derivability` send leftover wordiness to `/writing:be-concise` for text people read and to `/docs-hygiene:write-for-agents` for text agents load.
