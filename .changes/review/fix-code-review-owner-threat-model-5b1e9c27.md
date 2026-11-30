---
bump: patch
---

### Fixed

- `/review:code-review` applies an owner threat model that the repository's own review criteria declare on the default branch. Weakening, narrowing or removing a friction hold the declaration names is no finding and sets no `hold`, even where a wrapper prompt rates a narrowed hold CRITICAL; the review names it in one summary line. A hold on untrusted provenance, an untrusted spec or a path in the declared takeover set is still judged, and pull request text never widens the exemption. A repository with no such declaration is reviewed as before.
