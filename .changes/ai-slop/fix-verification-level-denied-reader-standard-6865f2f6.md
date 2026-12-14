---
bump: patch
---

### Changed

- **A refused or denied `read-verification.sh` call resolves `standard`, not `light`.** When the session cannot run the reader it cannot tell whether the team set a level, so it keeps the same floor an invalid or unparseable level gets ([verification level](../../docs/contracts/verification-level/README.md)).
