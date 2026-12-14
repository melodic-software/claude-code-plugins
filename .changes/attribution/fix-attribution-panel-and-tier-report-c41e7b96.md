---
bump: patch
---

### Fixed

- **`audit` runs the judge panel at every verification level.** Step 8 now says so. Some `light` runs skipped the judges, although `light` skips only the review and refutation passes.
- **`audit` reports why a finding has its tier.** The report gives the rule that set the tier from the evidence, and for a tier below `fingerprint-confirmed` says once that judge confidence or a unanimous panel never raises it.
