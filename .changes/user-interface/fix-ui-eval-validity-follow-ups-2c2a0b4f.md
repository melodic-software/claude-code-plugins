---
bump: none
---

Eval cases only. `design-order-settings-layout` now asks for the order of work inside `user-interface:design` instead of which skill to run, so its prompt no longer gives the answer away. `animation-audit-trigger` is renamed `animation-audit-seeded-defects`, because it no longer measures routing. The `expected_outcome` of 11 `audit` cases now allows a Write under the plugin data folder, as their `no-write` graders already do, and the judges of `audit-fix-asks-per-finding` and `audit-launch-fix-asks-first` no longer count that Write as an applied change. Whether the five skills fire on natural phrasing is measured only by the probes under `probes/`, which run on demand, not in CI. No skill behavior changes.
