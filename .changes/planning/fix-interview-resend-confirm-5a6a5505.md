---
bump: patch
---

### Fixed

- `/planning:interview`: a correction re-sends only the changed question, with `(changed)` after
  its title, and names the unchanged questions in at most one plain line.
- `/planning:interview`: a rejected technical recommendation gets its crux question from the
  replies spoke, which is read before a reply is recorded, so the rejected row is no longer
  recorded with no question.
- `/planning:interview`: the confirmation gate reads `confirm.md` before any restatement, and a
  run with no register writes the confirmation parts itself in their line shapes, with no table
  and no note about skipped checks.
