---
bump: minor
---

### Added

- **`audit-instructions`: row I43 flags an unqualified "never".** On a `fable-5-2` target, a line that directs with "never" and names no exception, condition or approval step is a candidate, and the remediation proposes "ask before X", a deny rule or hook, or the stated exception, each applied only on the operator's approval. `instruction-scan.sh` seeds it outside code spans.

### Changed

- **`audit-instructions`: I10 fires on `haiku-5-5` targets.** The Haiku 5.5 guide lists the `reasoning_extraction` refusal category for that model.
- **`audit-instructions`: I8-e is hedged on `opus-4-8` targets.** A forced status cadence there is reported as advice to try removing it and re-test, with no cadence cap proposed.
