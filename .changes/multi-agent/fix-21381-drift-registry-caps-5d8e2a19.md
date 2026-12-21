---
bump: patch
---

### Fixed

- Raise `AREA_CAP` in `workflows/drift-audit.js` from `40` to `60` so repo-mode audits no longer drop 13 of 53 repository areas before `CLAIM_CAP`, keeping cap logging and `CLAIM_CAP`/`VERIFY_CAP` unchanged; document the 2026-12-21 `docs-raw.sh` `MAX_BODY=28000` / `pickSections` `27000`-byte bound beside `DEFAULT_SLICE_CAP` in `workflows/registry-audit.js` (Refs: #21381).
