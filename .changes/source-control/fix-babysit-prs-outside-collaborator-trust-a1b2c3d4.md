---
bump: patch
---

### Security

- `babysit-prs`: require listed human user IDs from the configured trusted-actors list (`trusted_actors_source` / `standards_repository` or `.github/standards/trusted-actors/trusted-actors.json`) in granting checks (`is_human` and Dependabot `counted_requests`) so unlisted outside collaborators with write/admin access are not treated as trusted people, while keeping private organization members (even when reported as `CONTRIBUTOR`), repositories without a list, and blocking checks (`BLOCKER_ASSOCIATIONS`) working as documented ([#23762](https://github.com/melodic-software/claude-code-plugins/issues/23762)).
