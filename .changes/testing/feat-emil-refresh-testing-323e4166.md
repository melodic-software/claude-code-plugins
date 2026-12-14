---
bump: minor
---

### Added

- `/testing:write` routes animation and transition tests to a new motion context: invariant assertions for rest state, no jump, duration within the project's budget, exit no longer than entrance and reduced motion removing movement. A frame-value baseline is allowed only as a temporary pin.

### Changed

- `/testing:run-e2e worst-case` says two lines is usually fine for a wrapped name and four means the column is too narrow, so widen the column rather than cut the name.
