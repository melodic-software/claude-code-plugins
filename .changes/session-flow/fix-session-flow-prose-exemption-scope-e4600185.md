---
bump: patch
---

### Fixed

- **`workflow`: the prose and comment exemption never covers skill, instruction or agent prose.** A `SKILL.md`, `context/` or `reference/` file, a rule, `CLAUDE.md` or `AGENTS.md` is behavior, so an edit to it is verified like code; the philosophy section, the pre-PR scope tips and Stage 11 now say so.
