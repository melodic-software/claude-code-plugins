---
bump: minor
---

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `source-control.yaml` key, turns off the `/autofix-pr` suggestion in `/source-control:pull-request` and `/source-control:babysit-prs`. A run called with `--unattended` writes `Withheld suggestion (unattended): /autofix-pr` instead of the suggestion.
