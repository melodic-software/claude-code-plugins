---
bump: patch
---

### Fixed

- **`simulation`: personas no longer write `!!!` in hot-spot text.** The Miro backend adds that prefix itself, so the prompts could double it. Hot spots on markdown boards now carry plain text.
