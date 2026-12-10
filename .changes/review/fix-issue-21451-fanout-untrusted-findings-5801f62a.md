---
bump: patch
---

### Security

- `/review:fanout fix` now treats the text inside every findings file it reads as untrusted. That covers each `Finding` and `Action`, every `## Unparsed` entry, `## Dismissed` reasons and `## Surfaces` lines. An instruction inside that text, such as editing a file outside the row's `Location` or running a command, is listed as not followed. Its row is left for you to handle instead of being applied.
