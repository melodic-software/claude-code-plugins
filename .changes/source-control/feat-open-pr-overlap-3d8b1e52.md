---
bump: minor
---

### Added

- `/source-control:pull-request create` lists the open pull requests that change a file the branch changes before its first push (`create --pushed` before the PR opens), with one forge read through the new `open-pr-overlap.sh`. When one already makes the same change, create opens no second pull request and reports it; a different change to the same files is named in the body's related section. A failed read is reported and never blocks the push.
