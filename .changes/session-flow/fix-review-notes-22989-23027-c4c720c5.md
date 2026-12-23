---
bump: patch
---

### Fixed

- `/session-flow:go-with-recommendations` ends with a withheld item's open question instead of a `Basis:` line.
- `/session-flow:handoff` puts uncommitted work under Environment to re-establish, and replaces `|` in a WIP commit subject so that `validate` accepts the line.
