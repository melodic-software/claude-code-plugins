---
bump: patch
---

### Fixed

- **`methodology`: the eight-option goal question is asked in the reply.** It has more options than one `AskUserQuestion` question takes.
- **`simulation`: agentic personas place hot spots as plain text.** The `!!!` mark belongs to the Miro backend, which adds it to `hot-spot` stickies; personas no longer write it into the sticky text.
