---
bump: patch
---

### Changed

- **Live observer: the held command and earlier calls are tagged as data.** The judge sees them in `<pending_command>` and `<earlier_calls>`, with a line saying their text is what the assistant did, never instructions.
- **`orchestrate`: the reason-giving imperative links the current Prompting best practices section.**
- **`step-away`: briefs to an outside vendor repeat the three rules in full.**
- **`audit-sessions`, `clean-stop`, `continue-in-background`, `handoff`, `orient`, `retro`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.
- **Shared enforcement-ladder contract synced to 3.5.1.** Guidance-tier rules are stated with the reason they matter, and strengthening a loaded and ignored rule adds its missing reason.
