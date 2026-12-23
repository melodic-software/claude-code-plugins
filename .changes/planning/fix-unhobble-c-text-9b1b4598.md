---
bump: patch
---

### Added

- The interview's sweep gate (`check-open-questions.sh --procedure`) compares each quoted fact that names a file and line with that file, and fails on a quote the file does not hold there. The fresh-context quote check now runs only for facts that settle a blocking item or quote a web page.

### Changed

- `/planning:plan` reads the execution-shape analysis, and the rules for stub, model-run, tracker-write, planned-breakage and large-scale phases, only when a plan has such a phase.
- Work that needs no design records one line, `No design needed: <reason>`, instead of a coverage table.
- `/planning:devils-advocate` starts unasked only for a HIGH or CRITICAL blast radius.

### Fixed

- Interview steps point to the files that now hold the sections they name.
