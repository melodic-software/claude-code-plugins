---
bump: patch
---

### Changed

- Extract Bash word/path parsing (`shell_words.py`, `bash_reads.py`, `bash_paths.py`) and permission-denial classification (`validity_case.py`, `denial_sandbox.py`, `denial_matchers.py`, `denial_extract.py`, `denial_report.py`, `validity_denials.py`) out of `run-validity.py` into focused sibling modules with dedicated unit tests.
