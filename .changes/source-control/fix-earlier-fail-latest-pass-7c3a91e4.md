---
bump: minor
---

### Changed

- The pr-merge gate's verdict reader (`babysit_verify_evidence.py`) now lets a newer pr-verify pass at the head clear FAILs at earlier heads of the same pull request even when the change is the same, such as a head that only merges the base: pr-verify's newest verdict governs. Each such clear writes one `babysit-verify-supersede` JSON line to stderr (pull request, head, failed heads, time, mode). The new `merge.earlier-fail-supersede` key in `docs/conventions/pr-pipeline.yaml` sets the rule: `latest-pass` (the default) or `same-change-carries`, which keeps the earlier rule that a FAIL carries to a later head with the same change. Either of the base's and the default branch's configs setting `same-change-carries`, or an invalid value, applies `same-change-carries`. A FAIL at the head itself still refuses.
