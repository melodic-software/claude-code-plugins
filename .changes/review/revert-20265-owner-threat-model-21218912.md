---
bump: minor
---

### Changed

- `/review:security-review` no longer reads an owner threat model from the repository's review criteria: weakening, narrowing or removing a friction hold (a path, trust-path, person-approval or bot-author hold, or a pin or repin ceremony) is again exempt from findings in every repository, as before. The declared-threat-model behavior is withdrawn because its post-merge eval scored below the no-plugin arm.
