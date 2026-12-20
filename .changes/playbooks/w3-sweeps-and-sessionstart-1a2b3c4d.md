---
bump: minor
---

### Added

- `repo-sweep`: add single-pass multi-repository `audit` action (`reference/fleet-audit.md`) and `catalog.sh --fleet-audit` filter to run read-only audit steps across selected repositories without `/clear` between steps, writing `<run-dir>/ranked-<repo-slug>.md` and `<run-dir>/duplicates.md` using guardrail-safe filenames for per-repository `next --from-audit` fixes (#20422).
