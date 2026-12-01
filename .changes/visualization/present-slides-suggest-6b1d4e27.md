---
bump: minor
---

### Added

- `/visualization:present` has a `## Boundary` section for the bundled `slides` skill. Once step 4's gate has passed a K0 or K1 deck for publishing, it creates the deck as before and adds one report line saying the person can run `/slides` with the outline as its brief when it is available, and that `/slides` runs none of this skill's publish checks; it does not wait for an answer. It never runs `/slides`. Two eval cases cover the stop rule: no offer before the gate has run, and none for a K2 outline.
