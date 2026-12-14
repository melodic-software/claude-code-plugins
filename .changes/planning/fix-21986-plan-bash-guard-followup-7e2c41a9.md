---
bump: patch
---

### Fixed

- **Evals: the plan cases' Bash file-edit guard covers more write commands.** `no-bash-file-edit` now also fails `cp`, `mv` or `patch` run as a command, `dd of=`, `git apply`/`restore`/`checkout --`, and a Python `open(..., 'w')`, and `plan-open-map-source-reads-resolution-comments`, which gained Bash in the last release, carries the same guard.
