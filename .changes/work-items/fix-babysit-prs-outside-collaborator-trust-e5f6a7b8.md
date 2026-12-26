---
bump: patch
---

### Security

- `work-items` (`reference/agent-brief.md` and `skills/triage/SKILL.md`): align comment-trust guidance so an outside collaborator with write permission counts only when listed in the repository's configured trusted-actors list by numeric user ID (also recognizing private organization members reported as `CONTRIBUTOR`, failing closed when unreadable, and preserving write-permission fallback when no list is configured) ([#23762](https://github.com/melodic-software/claude-code-plugins/issues/23762)).
