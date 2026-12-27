---
bump: minor
---

### Changed

- Compute the four deterministic cross-lane set checks (`overlaps`, `suppressionContradictions`, `unreadableMismatches`, `splitGroups`) directly inside `audit-pass` assembly (`assemble_findings.py`), avoiding redundant post-assembly LLM verification when lanes self-verified cleanly.
