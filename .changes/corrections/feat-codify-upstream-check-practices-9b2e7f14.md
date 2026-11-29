---
bump: patch
---

### Changed

- `/corrections:codify` reads the repository's own check commands and CI first: an existing check that is unwired, skipped or broken is the fix, proposed before a new check. A repository that runs no lint, type or test command locally or in CI is reported as its own finding.
- A part a check holds gets no new instruction line beside it, and a guidance-rung proposal places one example of the failure beside its line.
