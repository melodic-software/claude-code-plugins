---
bump: minor
---

### Changed

- `/discovery:research` answers a question about one documented fact (a version, default, flag or limit) itself, from the first-party page and release notes, with links. It starts no sub-agent and writes no `RESEARCH.md` for that question.
- `/discovery:trace-intent` answers directly when one record that is already named states the reason, with the quoted reason, its author and its link.
- Both still run in full when the team's verification level is `strict` or the answer will be quoted outside the session. `/discovery:trace-intent` also does so when an agent wrote the record.
