---
bump: minor
---

### Changed

- `/mutation-testing:audit` sorts surviving mutants itself under `verification: light` and `off`, and marks each label `unverified (<level>)`. Only `productive` and its cause take effect: a mutant it would call equivalent or arid stays unclassified in the report, the findings file and the replay gate. It listed every survivor unclassified before. The owner approved this on 2026-12-22 in place of the #13702 rule.
