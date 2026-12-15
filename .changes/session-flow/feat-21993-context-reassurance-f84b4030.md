---
bump: patch
---

### Changed

- **The observer's heavy-zone context note reassures the agent when auto-compaction is on.** When the context snapshot's basis is the auto-compact window, the note's second line says context use is no reason to stop or trim the task, and leaves any compact, clear or handoff choice to the fix line's natural break. With auto-compaction off or unknown the note is unchanged.
