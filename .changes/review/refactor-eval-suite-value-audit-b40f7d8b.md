---
bump: patch
---

### Changed

- **Fewer, sharper eval cases.** Removes 118 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one. The `fanout_diversity: model` case's stand-in route skill now gives two fan-out models under a Sonnet session, so the case runs the model roster it checks ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).
