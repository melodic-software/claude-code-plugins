---
bump: patch
---

### Changed

- The stop rule in `reference/guardrails.md` no longer lists reasons of its own. It uses the reasons the organization records in its governance docs, and without a recorded stop rule every event stops for a person.
- A repeated `cap-exceeded` stop on the same work item is now a kept control of its own, so it still stops for a person when the organization's reasons do not name cost.
