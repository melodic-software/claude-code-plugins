---
bump: patch
---

### Changed

- `/code-tidying:tidy` again reads 5-10 representative files and does an inline research pass before it edits, whatever the tidying's size. It still starts no explore or research skill unless the scope is too large to read.
- `/code-tidying:tidy` reads the commit messages behind the lines in scope, so a reason recorded only there becomes a candidate.
- `/code-tidying:tidy` defers a rename of a function that other repositories call, even when the request asks for it, and adds no alias.
- `/code-tidying:tidy` adds no comment about an outside limit when it has no link to give, under the `necessary` posture.
