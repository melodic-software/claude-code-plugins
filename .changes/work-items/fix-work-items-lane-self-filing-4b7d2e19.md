---
bump: minor
---

### Changed

- The `/work-items:track add` authorization gate now holds the one exception for an autonomous lane: where the repository's `filing_posture` resolves `allowed`, it may file a problem it observed itself without asking, the item enters normal intake, and filing it grants the lane no authority to act on it. The self-observation filing contract points at that gate instead of carrying its own exception.
