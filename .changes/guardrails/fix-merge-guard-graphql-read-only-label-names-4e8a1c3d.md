---
bump: patch
---

### Fixed

- The merge guard no longer refuses a read-only `gh api graphql` query whose arguments name a label mutation (`removeLabelsFromLabelable`, `deleteLabel`, `updateLabel`, `clearLabelsFromLabelable`), such as an introspection query: a literal document without the `mutation` keyword cannot run one. A document read from a file or stdin, or held in a variable, is still checked as before.
