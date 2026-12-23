---
bump: patch
---

### Added

- `check-body-sections.sh --link-line` checks the linkage line and the required headings of a pull request body in one command.
- `evidence-ocr.py --text` checks already extracted text for sensitive values with the same rules as an image.

### Changed

- `/source-control:commit` has one per-commit checklist and reads the working tree once.
- The review-reply rules live in one place, and the commit-message approval is stated once, with what an unattended run does.
- Queue workers name the reference files their brief depends on.
- The two rate-limit rules that bind only a paused lane moved to `paused-wait.md`, read while paused.
