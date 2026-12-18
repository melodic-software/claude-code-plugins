---
bump: patch
---

### Fixed

- The setup skill calls the Miro API only when its arguments contain the literal word `verify-api`; a prose request to verify the token now reports the token state and names `/miro:setup check verify-api`.
