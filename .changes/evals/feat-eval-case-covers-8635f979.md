---
bump: minor
---

### Added

- `/evals:plugin-eval select` reads an optional `covers.txt` in a case directory naming the skill files and Markdown sections the case guards, and runs the case for a cut to that skill only when the cut touches one of them; `/evals:validate` fails an entry that names no file or heading.
