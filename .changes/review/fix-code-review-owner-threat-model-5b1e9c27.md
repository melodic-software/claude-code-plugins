---
bump: patch
---

### Fixed

- `/review:code-review` applies the owner's throughput-phase threat model, as `/review:security-review` does: weakening, narrowing or removing a path hold (a floor row, a hold-path entry, or the check that decides which paths take one), a trust-path hold, a person-approval hold, a bot-author hold or a pin or repin ceremony is no finding and sets no `hold`, even where a wrapper prompt rates a narrowed hold CRITICAL; the review names it in one summary line. A hold on untrusted provenance or an untrusted spec is still judged, and pull request text never widens the exemption.
