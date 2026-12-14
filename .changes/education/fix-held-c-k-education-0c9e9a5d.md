---
bump: patch
---

### Fixed

- **`teach`: the HTML lesson guidance no longer says this marketplace ships no frontend-design skill.** When to delegate the visual design, and the link to Anthropic's plugin, are unchanged.
- **Evals: `te-root-ask-once` recognizes a workspace-root question asked as a label plus a choice.** Its `asks-root-once` grader needed a question mark in the same sentence as the location, so it failed replies that ask with "**Where learning state should live.** Pick one:". It still fails a reply that never asks, only announces or mentions the location, or asks twice.
