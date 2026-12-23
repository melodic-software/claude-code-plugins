---
bump: patch
---

### Changed

- The `clean` scripts read the open pull request of a branch, or else its newest one, name a branch correctly when a tag shares its name, take a gone upstream from git instead of the commit subject, count nested folders once in the scan total, count only ignored entries in `IgnoredCount`, match tracked paths literally, and find an operation in progress on git older than 2.31.
