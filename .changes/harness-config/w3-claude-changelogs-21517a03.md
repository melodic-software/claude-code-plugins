---
bump: patch
---

### Changed

- Update `audit/reference/required-permissions.md` with the Claude Code v2.1.341 sandbox credential-read default split (cached user login credentials denied by default on v2.1.341+; explicit `denyRead` or `credentials.files` still required on older clients and for custom/unlisted credential paths).
