---
bump: patch
---

### Fixed

- **`be-concise`**: the skill now tells Claude, at the point where it reads the target, not to rewrite text that an agent follows, such as a skill body or a rules file, and to name `/docs-hygiene:write-for-agents` instead. The rule stood only at the end of the skill, and runs noted it and rewrote the text anyway. Documents written for people, such as a README, a runbook or `CONTRIBUTING.md`, are still reshaped, even if agents read them too.
