---
bump: patch
---

### Fixed

- name no /ultrareview in the council and quality-gate pr reports when suggestions are off

  The Report section told the reply to end with the /ultrareview line in
  Boundary, with no exception for native_suggestions off, so 3 of 5
  post-merge suite runs (47170522391) named /ultrareview with suggestions
  off, as an offer or as a "not suggested" status line. The Report now
  ends with that line only when suggestions are on, and names neither
  /ultrareview nor /code-review ultra otherwise.
