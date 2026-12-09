---
bump: patch
---

### Changed

- Prune `confirm`, `measure`, and `setup` `SKILL.md` bodies by 52% while preserving eval-tested contract invariants (dropping the redundant `## Skill chaining` prose table and non-gating `education:quiz-me` / `session-flow:retro` / `toolchain:lint --fix` narrative notes in `confirm`), remove the retired `## Integration` heading in `measure`, and add byte-budget ceiling tests.
