---
bump: patch
---

### Changed

- state the testing.md config block's status as a legacy layer

  The README, `/testing:setup` and `resolve-config.sh --help` said the
  `yaml config` block in `<home>/testing.md` is "read for one more
  release", naming no release. All three now call it a legacy layer
  that `testing.yaml` wins over when both exist. The README upgrade
  note now says the block is read only while `testing.yaml` is absent,
  so `e2e_driver` and `reuse_running_instance` go in a personal layer
  until every member has upgraded. No behavior change.
