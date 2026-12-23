---
bump: patch
---

### Security

- On Windows with Python 3.12 or later, a `git` program in the audited repository no longer runs in place of the one on `PATH` when the audits, the suppression scanners or `/code-metrics:setup` start git.
