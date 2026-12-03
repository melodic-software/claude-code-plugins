---
bump: patch
---

### Fixed

- name no /ultrareview in the council report when suggestions are off

  With native_suggestions off, the council report ended with an
  /ultrareview offer or a "not suggested" status line, because the
  Report section ordered that line with no exception, and an unattended
  run wrote the withheld line. Off now leaves both out.
