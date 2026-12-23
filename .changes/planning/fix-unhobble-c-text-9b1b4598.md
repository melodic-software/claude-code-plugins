---
bump: patch
---

### Added

- The interview's sweep gate (`check-open-questions.sh --procedure`) compares each quoted fact that names a file and line with that file, and fails on a quote the file does not hold there. The fresh-context quote check now runs only for facts that settle a blocking item or quote a web page.

### Fixed

- `/planning:devils-advocate` says it starts unasked only for a HIGH or CRITICAL blast radius, as `/planning:plan` already does.
