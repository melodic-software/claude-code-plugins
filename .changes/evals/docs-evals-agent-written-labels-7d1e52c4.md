---
bump: patch
---

### Changed

- Calibrating a judge: agents write the sample labels, and you check a random part without seeing the label.

### Fixed

- `convert-evals-json.py` no longer turns a case's `expected_output` into a passing sample. That text describes a reply, so the grader looked labeled when it wasn't. The converter now prints a note that asks for one reply that must pass and one that must fail.
