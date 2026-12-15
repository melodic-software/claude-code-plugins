---
bump: none
---

Retires the eval cases `tv-recomputed-invoice-total` and `k36-cart-total`, which scored the same without the plugin and whose unnamed prompts left their skills unloaded in most runs; `k36-cart-total-named` keeps the cart task with `testing:write` named. `tv-recomputed-invoice-total` passed all 10 runs without the plugin and all 7 plugin runs in which `testing:test-value` never loaded, so no change to that skill could make it fail. `tv-gateway-charge-once` names `testing:test-value` and drops a judge with no labeled samples that repeated its other judge, and `wr-integration-shared-library` replaces its unlabeled judge with a check that the reply names both documented test locations. Nothing the plugin ships changes.
