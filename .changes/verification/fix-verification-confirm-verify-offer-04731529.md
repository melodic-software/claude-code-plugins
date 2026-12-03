---
bump: patch
---

### Fixed

- offer /verify for library source and never name it when off

  confirm's Routing now says product source counts as a runtime surface
  even as a library function, and skips the offer only for a diff of
  tests or docs; it no longer also skips "code with no runtime surface",
  which models read as covering a library helper. With native
  suggestions off, the reply never names /verify, not even as a status
  line. The on case gains a no-declined-offer grader so a reply that
  names the offer as skipped, not made or withheld no longer passes.
