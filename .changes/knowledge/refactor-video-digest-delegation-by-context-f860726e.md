---
bump: patch
---

### Changed

- **`video-digest`: Pass 1 sheet triage and the post-promotion review no longer have to run in subagents.** The context-cost rule decides when to delegate them, as it does for the other stages. Every contact sheet still needs a model's vision verdict, and `triage-agentic-required` still fails selection-signal or heuristic triage.
