---
bump: patch
---

### Fixed

- Refuse a Bash command holding a here-doc with no closing delimiter line in both the shell and Node command readers, on every shfmt version: shfmt v3.15.0 parses such a here-doc and reads the following lines as its text while bash runs them.
- block-cross-domain now denies a command the reader cannot parse, like the other guards, instead of treating the no-parse as a guard crash and letting the call through.
- `/guardrails:setup` warns on shfmt v3.15.0 and later through a new optional `shfmt-tested-range` check that names mvdan/sh#1494 and the unclosed here-doc change; the README requirement and the shfmt parse-differences reference say the same.
