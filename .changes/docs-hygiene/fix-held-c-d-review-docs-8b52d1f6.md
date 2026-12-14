---
bump: patch
---

### Fixed

- **`compress` applies the exit-status lint rule only when the lint command takes just the edited file.** A clean baseline followed by a non-zero exit is a new failure for a single-file run; a whole-repo run's exit status alone no longer reverts a good edit, and a rising failure count in another file still reverts it.
- **`compress` and `extract-ssot` context files point at the sections that hold their rules.** The fan-out brief cites SKILL.md "Articles" for single-file restatement deletion, and the extract-ssot cross-references send code and config readers to the advisory rows of `decision-framework.md` "Output type: rule file vs skill", which owns the full table.
