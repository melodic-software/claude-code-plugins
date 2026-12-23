---
bump: patch
---

### Fixed

- `setup`: the check no longer says a missing or too-old Python makes the guard fail open. It says what the launcher does: deny `hygiene.py` commands and the clean skill's guarded calls, block `/disk-hygiene:clean`, and let other commands through unchecked with a notice. The check still reports a FAIL. The Windows `python3` alias probe's message is corrected the same way.
