---
bump: patch
---

### Changed

- The cross-repository scans of `/coupling:reduce` report bad input the same way: a label is built from only the host and path of the origin URL, an entry with an empty path is skipped, and a repository list that cannot be read exits 2 with a one-line reason. The second-list check skips a JSON file nested too deeply to read and goes on with the next one.
