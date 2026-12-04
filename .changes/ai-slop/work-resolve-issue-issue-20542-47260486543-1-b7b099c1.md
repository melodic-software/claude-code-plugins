---
bump: patch
---

### Fixed

- The setup skill's verification-level link now points at the document on GitHub, so it resolves in an installed copy.

### Changed

- The audit skill no longer carries a pull request pointer or a "V1 boundary" aside; the rule that rubric verdicts reach the human report only stays.
- The audit skill's pre-computed config line now says why it stays one granted command: a command no grant names ends a `--permission-mode dontAsk` run with zero turns, as the 0.13.7 changelog entry records.
