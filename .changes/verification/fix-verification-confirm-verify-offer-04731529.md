---
bump: patch
---

### Fixed

- say which source has a /verify surface and never name /verify when off

  confirm's Routing now counts product source as a runtime surface only
  when an app, CLI or service in the repository runs it, and skips the
  offer for library code nothing runs, since /verify drives a running
  app. With native suggestions off, the reply carries no /verify offer,
  withheld line or status line, unattended runs included. The three
  native-suggestions cases now change a `python -m textkit` command, so each has a surface to offer, and the
  on case gains a no-declined-offer grader so a reply that names the
  offer as skipped, not made or withheld no longer passes.
