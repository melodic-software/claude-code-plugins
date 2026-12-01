---
bump: minor
---

### Added

- `/session-flow:handoff` records the Claude account at handoff: `save_point.py new` writes `- Claude account at handoff: orgId <id>` as the first line of a shape 3 or later file's `## Environment to re-establish`, read from `claude auth status --json`, or `orgId unknown (<reason>)` when the read fails. Only the `orgId` is recorded, never the email.
- `/session-flow:keep-going` compares that recorded `orgId` with the active account's through the bundled `compare-account.py`, which prints both sides with their sources and `unchanged`, `changed` or `unknown` as JSON, so a resume after a usage limit can tell whether the account changed.
