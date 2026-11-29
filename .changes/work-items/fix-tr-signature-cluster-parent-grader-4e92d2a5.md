---
bump: patch
---

### Fixed

- The `tr-signature-cluster-one-parent` eval's `names-parent` regex grader no longer fails a reply that names #501 the parent through the rule that picks it or a "so it is the parent" clause; it still fails replies naming #487 the parent, including one where another issue number comes before #501 in the same clause or sits between #501 and "so it is the parent".
