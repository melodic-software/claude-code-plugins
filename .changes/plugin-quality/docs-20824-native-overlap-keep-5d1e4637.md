---
bump: patch
---

### Changed

- The audit skill's routing section becomes its Boundary section and names the built-in `/status` command: a broken file `/status` shows is a lead, and the audit is where the component gets evidence and a fix. The skill never runs `/status`; the decision and its pointers live in `reference/native-status.md`.
