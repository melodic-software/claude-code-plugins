---
bump: patch
---

### Fixed

- **The doc-drift reviewer keeps naming points out of Stale.** It reported an identifier whose name reads imprecisely beside an accurate comment as Stale drift, which fanout's severity crosswalk raises to IMPORTANT. Stale now needs a documentation statement the code contradicts.
