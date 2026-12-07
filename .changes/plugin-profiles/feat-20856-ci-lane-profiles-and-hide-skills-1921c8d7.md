---
bump: minor
---

### Added

- **`ci-lane` and `loop-lane` shipped profiles.** Add `profiles/ci-lane.yaml` (`always_on: false`, minimal headless core plugins for CI lanes) and `profiles/loop-lane.yaml` (`always_on: false`, explicit operator loop plugin set keeping `babysit-loop`, `babysit-prs`, `attend-queue`, and `work-loop` exposed for `/loop` sessions).

### Changed

- **Interactive profiles hide loop-lane operator skills by default.** Add `hide_skills` for `source-control:babysit-loop`, `source-control:babysit-prs`, `work-items:attend-queue`, and `work-items:work-loop` to `profiles/always-on.yaml` and `profiles/ci-lane.yaml`, keeping interactive slash catalogs free of loop-lane operator skills while `loop-lane` retains them.

### Fixed

- **Empty `skillOverrides` containers drop when switching or resetting profiles.** Drop profile-created empty containers in `commit` and `editText` so switching from a profile with `hide_skills` to a profile without them (or finishing a cut-off reset) does not leave an empty `skillOverrides: {}` object behind.
