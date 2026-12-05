---
bump: patch
---

### Changed

- An admin merge in `pull-request` now runs as one command that confirms the required checks first: `gh pr checks <N> -R <owner>/<repo> --required && gh pr merge <N> -R <owner>/<repo> <method flag> --admin`. The GitHub merge command reference holds the full form, and the pull-request merge reference and GitHub provider table point at it.
