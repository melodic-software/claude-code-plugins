---
bump: minor
---

### Added

- **`audit-instructions`: per-lane catalog-versus-surface input sizes.** `lane-runs.sh inputs` reads the partition output and writes `lane-inputs.tsv` under the run directory. For each lane it records catalog bytes, memory-layer surface bytes, other surface bytes, estimated tokens, and the catalog share. It only reads target surfaces, and audit verdicts are unchanged. The measurements are input data for slicing `reference/criteria.md` per lane later.
