---
bump: patch
---

### Changed

- `/corrections:codify` reads the repository's own check commands, pre-commit hooks and CI first: an existing check that is unwired, skipped or broken is the fix, proposed before a new check. A repository that runs no lint, type or test command in a pre-commit hook or in CI is reported as a separate finding after the "no guardrail" one, never in its place.
- A part a check holds gets no new instruction line beside it, and a guidance-rung proposal places one example of the failure beside its line.
