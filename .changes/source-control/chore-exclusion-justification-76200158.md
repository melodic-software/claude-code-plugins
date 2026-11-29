---
bump: patch
---

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone.
- The babysit-prs hold-path closure test no longer reads a git `:(exclude)` pathspec in a workflow as a script that workflow runs.
