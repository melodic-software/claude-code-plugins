---
bump: minor
---

### Changed

- The `/work-items:track add` authorization gate now holds the one exception for an autonomous lane: where the repository's `filing_posture` resolves `allowed`, it may file a problem it observed itself without asking, along with the contract's dedupe comment or reopen, using only the flags that keep the item raw intake on the `needs-triage` floor. No step of that filing asks the user: the contract's dedupe step replaces the duplicate and rejected-concept checks, and any doubt goes to a local note. Filing grants the lane no authority to act on the item, and the lane never triages or admits it. Under `manual-only` the lane writes a local note instead, and `/work-items:work` records a deferred finding in that note and the PR's `## Related` section in place of a filed issue. The README and the `filing_posture` schema description say `allowed` also permits this filing. The self-observation filing contract points at that gate instead of carrying its own exception.
