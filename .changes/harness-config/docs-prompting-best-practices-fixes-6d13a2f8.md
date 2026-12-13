---
bump: patch
---

### Added

- **`audit-instructions`: check I18-b flags conversation history rewritten between requests** on Fable 5.1 and 5.2, Opus 5.5, Sonnet 5.5 and Haiku 5.5, with its own finding id.

### Changed

- **`audit-instructions`: criteria follow the current Prompting best practices.** I6 remediation adds the reason first (and, for output-format prohibitions, what to do instead); I8 and I9 no longer flag ordered step lists or problem-method-answer worked examples; I20 adds the continuation and classification remedies for prefill; I23 flags a directive to stop or hand off on low context on every model, while its count-disclosure arm stays scoped to Fable 5 and 5.1; I28 restates its scope.
- **`audit-prompting-postures`: each posture states which models it applies to.** P5, P11, P12 and P14 carry a model condition (P8 keeps its own); P13 applies on every model through two converging guides.
- **`draft-auto-mode-rules`: Phase 2 asks for five things per rule**, adding why the entry exists; the condition the transcript shows moves to the `covered` line.
- **`audit-instructions`, `audit-permission-grants`, `audit-permission-state`, `draft-auto-mode-rules`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.
- **Shared enforcement-ladder contract synced to 3.5.1 and detector-findings contract synced to 3.12.3.**
