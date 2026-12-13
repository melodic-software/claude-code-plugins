---
bump: minor
---

### Added

- `/attribution:audit`'s `list-corpus.sh` accepts `--repo <dir>`, which scans that directory as if run from inside it and reads that repository's config cascade, and `--unattended`, a non-interactive caller marker that leaves the output unchanged.

### Changed

- The bundled `excluded_paths` default now also declines eval trees (`**/evals/**`) and changelogs (`**/CHANGELOG.md`); a config layer that sets `excluded_paths` still replaces the default whole.
- `list-corpus.sh` filters and renders the corpus in one awk pass instead of a per-file shell loop, so a repository-wide listing of about 9,000 files drops from about 8 seconds to under 1.
