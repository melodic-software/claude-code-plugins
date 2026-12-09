---
bump: minor
---

### Changed

- The `/work-items:track add` authorization gate now holds the one exception for an autonomous lane: where the repository's `filing_posture` resolves `allowed`, it may file a problem it observed itself without asking, using only the flags that keep the item raw intake on the `needs-triage` floor. Filing grants the lane no authority to act on the item, and the lane never triages or admits it. The README and the `filing_posture` schema description say `allowed` also permits this filing. The self-observation filing contract points at that gate instead of carrying its own exception.
