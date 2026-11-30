---
bump: minor
---

### Changed

- `merge.earlier-fail-supersede` (`latest-pass` by default, or `same-change-carries`) decides whether a newer pr-verify pass at the head clears FAILs at earlier heads of the same change. Under `latest-pass`, pr-verify's newest verdict governs, and ci-status's log carries a `babysit-verify-supersede` line for each clear. `same-change-carries` keeps the earlier carry-forward. The schema, the README's "Verifier verdict" item and the default config carry the key.
