---
bump: patch
---

### Fixed

- `/evals:plugin-eval select` now maps a `SKILL.md` cut that applies only under a flag to the cases whose prompt passes that flag. A cut line counts as flag-conditioned when its paragraph or list item opens with a "With `--flag`, ..." clause, before and after the edit. The skill's other cases move to `affected-no-run:`. When no case passes the flag, `uncovered:` names the skill with its flags, such as `mutation-testing:audit(--exercised,--record-mutants,--replay-mutants)`. Before, any cut in a skill selected every case of that skill, so a cut to the `--exercised` paragraph of `mutation-testing:audit` ran 21 cases where only 2 can reach it.
