---
bump: patch
---

### Changed

- **`video-digest`: Pass 1 sheet triage and the post-promotion review no longer have to run in subagents, and a high-volume watch no longer forces fan-out.** The skill's delegation rule decides, as it does for the other stages; high volume is a signal that delegating is usually worthwhile. Every contact sheet still needs a model's vision verdict, and `triage-agentic-required` still fails selection-signal or heuristic triage.
