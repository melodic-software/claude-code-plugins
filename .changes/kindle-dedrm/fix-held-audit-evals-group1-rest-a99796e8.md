---
bump: patch
---

### Fixed

- **`manage` references and the drift report say the techy-notes tutorial was removed, not
  paywalled.** `reference/sources.md` stated both that the successor article sat behind a
  subscription and that it returned HTTP 404; the 404 probe is current. The Primary tutorial notes,
  the Kindle_Key_Finder rows, `reference/troubleshooting.md` and the `check-drift.sh` messages no
  longer send a subscriber to read an article that no longer exists, and the pointer to an
  MSIX-successor note that no reference file holds is gone.
