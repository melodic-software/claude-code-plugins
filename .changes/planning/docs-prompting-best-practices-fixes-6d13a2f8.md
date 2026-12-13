---
bump: patch
---

### Changed

- **`plan-panel` workflow: prompts tag their inputs and put them first.** The brief uses `<task>` and `<context>`, drafts sit in `<drafts>` with an id per draft, and the judge and synthesis prompts lead with the drafts and scores before the instructions.
- **`plan`: the plan-reviewer template opens with its tagged slots** (`<review_conventions>`, `<brief>`, `<design>`, `<plan>`), then the role and reading order.
- **`draft-goal-condition`, `plan`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.
- **Shared session bridge: the channel instructions say to run the command in the `next` field of the events tool's result** to apply the session's reply.
