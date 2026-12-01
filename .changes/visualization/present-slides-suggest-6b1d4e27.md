---
bump: minor
---

### Added

- `/visualization:present` has a `## Boundary` section for the bundled `slides` skill. After writing a K0 or K1 outline, it tells the person they can run `/slides` with the outline as its brief when it is available; it never runs `/slides` and never offers it for a K2 outline, since `/slides` publishes without this skill's publish gate. Two eval cases cover the offer and its K2 exclusion.
