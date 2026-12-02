---
bump: patch
---

### Changed

- The persist-findings adapter cites the detector-findings contract for the destination, and the audit rubric gains a `## Contents` block.
- The bundled detector-findings contract names `/harness-config:audit-instructions` checks I31-I33 instead of linking that skill's private criteria file.
- `/attribution:audit`: the dispositions reference is now the marketplace contract `docs/contracts/link-dispositions/README.md`, bundled at the same skill path as a generated copy, so CI lanes cite the contract.
