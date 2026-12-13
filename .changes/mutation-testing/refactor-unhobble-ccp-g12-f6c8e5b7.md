---
bump: patch
---

### Changed

- `audit` Phase 4 offers a fresh-context (non-fork) subagent for survivor classification under `standard` and prefers it when more than five mutants survived, instead of requiring one; under `strict` it is always dispatched. The handover stays limited to the artifact, the mutated line, its surrounding code and the covering tests; the verification-level switch and the evidence bar for equivalent and arid verdicts are unchanged.
- Without a cross-vendor advisor, the equivalence call follows the same split.
- The bundled `detector-findings` contract copy is synced to 3.12.4.
