---
bump: minor
---

### Added

- Standalone, zero-dependency, read-only Stage 1 scripts `ci-health.mjs`, `disconnected.mjs`, and `dependency-staleness.mjs` under `skills/find/scripts/` emitting schema-valid `candidate-handoff/v1` JSON (`--repo`, `--json`, `--unattended`), with unit tests covering bounded CI date windows, unchanged-SHA retries, doc-only trigger waste, unpinned tags, dark and permanently-on stale flags (excluding ops kill-switches), dead config/env keys without secret leakage, and high-signal EOL/advisory/major-lag dependency rot (#20701).
- Vendored shared docs lookup and cache scripts (`fetch-docs.sh`, `fetch-docs-generic.sh`, `docs-cache.sh`, `docs-cache-notes.sh`, `html2md.py`) and `reference/docs-lookup-procedure.md` registered in `scripts/shared-copies.txt` (#20701).

### Changed

- Updated `skills/find/context/ci-health.md` and `skills/find/context/disconnected.md` to invoke the new Stage 1 scripts and replaced stale `"Repo as parameter"` references with `SKILL.md` "Repositories" (#20701).
