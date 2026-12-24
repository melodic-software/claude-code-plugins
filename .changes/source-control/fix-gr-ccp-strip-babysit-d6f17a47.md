---
bump: patch
---

### Changed

- The babysit-prs scripts lose their comments and docstrings, except those that `--help` prints and those in `babysit_postmerge_remediate.py`. The rules for how a change is rated are in `reference/diff-risk.md`, and the GitHub and git behavior the scripts work around is in `reference/platform-behavior.md`. Merge decisions are unchanged.
