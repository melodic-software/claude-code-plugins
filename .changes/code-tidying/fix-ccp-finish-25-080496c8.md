---
bump: patch
---

### Changed

- `commented-out-code.py` reads all PowerShell files of a run with two `pwsh` starts instead of two per file, `added-lines.sh` runs two `git diff` commands instead of one per changed file, and `dead-code-scan.sh` looks up file ages in parallel.

### Fixed

- `changed-code-files.sh` lists code files inside a new untracked directory, and `scope-code-files.sh` lists the whole repository when it runs from a subdirectory of a clean checkout.
- `dead-code-scan.sh` scans files with non-ASCII paths, ignores `log.showSignature` when it reads file ages, and counts analyzer states correctly for any root directory name.
- `rank-comment-targets.py` counts churn for files with non-ASCII paths, no longer counts the line after a C# comment as a comment, and matches `--allow-path` patterns with their leading dot.
- `detect.sh` exits 2 when the `--paths-file` file is missing, and counts a repeated file once in the `--exclude-from` note.
