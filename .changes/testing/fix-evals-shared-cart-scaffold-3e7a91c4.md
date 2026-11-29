---
bump: patch
---

### Fixed

- The cart project that `k36-cart-total`, `k36-cart-total-named`, `write-first-*` and `write-refactor-*` start from now lives in `evals/fixtures/cart-project.sh`, and the shop command line those `write-first-*` cases add lives in `evals/fixtures/shop-cli.sh`. Before, those cases ran another case's `scaffold.sh`, which a run of selected cases does not copy, so each of them failed with exit 127 unless the case it borrowed from was selected too.
