---
bump: minor
---

### Changed

- **`audit-instructions`: I8-a fires on `opus-5-5` and `fable-5-2` targets.** The instructed self-check removal carries forward from the Opus 5 guide to a more capable later model unless that model's guide speaks to verification instructions. It stays inert on `sonnet-5-5` and `haiku-5-5`, whose guides back a verification line.
- **`audit-instructions`: I8-a never flags a runnable check behind a done claim.** A line that satisfies posture P13 is not a finding on any target. Criteria 1.36.0.
