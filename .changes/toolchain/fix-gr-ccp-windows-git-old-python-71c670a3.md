---
bump: major
---

### Changed

- **Breaking on Windows only:** the suppression scanner of `/toolchain:ratchet` needs Python 3.12 or later there and exits 2 below it. Other systems keep 3.11. An older Python on Windows looks for programs in the working directory first, so a `git` program in the scanned repository could run in place of the one on `PATH`. Migration: install a current Python from https://www.python.org/downloads/, or set that version in the Windows CI job that runs a refreshed copy.
