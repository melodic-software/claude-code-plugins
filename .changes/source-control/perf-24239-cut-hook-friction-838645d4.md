---
bump: patch
---

### Fixed

- Retry `gh event listen` once in `ready-wait.sh` after `terminal-pr-subscriptions.sh` prunes terminal PR subscriptions on HTTP 422 subscription-limit errors, matching `monitor-poll.sh` before falling back to timer reads. (#24239)
- Update `pull-request/SKILL.md`, `babysit-prs/reference/loop.md`, and `reference/providers/github/README.md` to lead with `gh event listen` + prune-on-422 rather than 90 s REST polling. (#24239)
