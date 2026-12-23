---
bump: patch
---

### Changed

- `/code-tidying:tidy` reads the commit messages behind the lines in scope, so a reason recorded only there becomes a candidate.
- `/code-tidying:tidy` defers a rename of a function that other repositories call, even when the request asks for it, unless the request already accepts that break. It adds no alias.
- `/code-tidying:tidy` adds no comment about an outside limit when it has no link to give, under the `necessary` posture.
