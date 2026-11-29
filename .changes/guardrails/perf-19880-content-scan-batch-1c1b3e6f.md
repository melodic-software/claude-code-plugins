---
bump: patch
---

### Changed

- The `pre-commit-content` and `pre-push-content` scans read every staged or pushed file with one `git cat-file --batch` and filter the added lines in one `awk` run. A scan used to start `git` and `awk` once per file. The number of processes a scan starts no longer grows with the number of files, and its findings are the same. On bash older than 4.1, such as the bash 3.2 macOS ships, the scan reads each file on its own and reports the same findings.
