---
bump: patch
---

### Fixed

- `/source-control:babysit-prs` now names the line and the reason when `docs/conventions/source-control.yaml` is outside the YAML subset it reads. Before, it named only the file.
- The errors about a setting there with the wrong shape or an unknown value (`babysit_*`, `trusted_actors_source`, `standards_repository`) now say how to fix it and what is not a fix.
