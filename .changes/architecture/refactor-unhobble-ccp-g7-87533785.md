---
bump: patch
---

### Changed

- **`setup` reports each key as `old -> new` without a fixed re-read.** The Edit or Write tool result already confirms the write; the skill re-reads a target only after a write whose result does not confirm it, such as a shell redirect.
