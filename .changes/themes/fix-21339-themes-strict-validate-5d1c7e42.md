---
bump: patch
---

### Fixed

- `claude plugin validate --strict` no longer reports type errors in the bedroom theme's own files: relative imports use the `.js` form, the scene parts narrow possibly-undefined lookups with tuple types and destructuring, and the test stubs return the shapes the current event types declare. The drawn scene is unchanged.
