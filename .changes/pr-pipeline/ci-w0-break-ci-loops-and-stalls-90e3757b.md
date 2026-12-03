---
bump: patch
---

### Changed

- `ci-status` (`pr-require-checks.yml`) no longer fails a first push when no `pr-verify` status exists on the head yet (foreign `pr-verify` statuses for another pull request and non-pass states still fail) and no longer polls in-progress review lanes for up to 15 minutes (relying on `pr-dispatch-feedback` event-driven re-runs).
- `check-wip-cap` treats `wip.held-cap` as alert-only (`held_over` and `::warning::` stay active, `pause_reason` is `wip` only), and `pr-pipeline.yaml` removes `max-open: 10` (`needs-human`) from the six `pr-unblock-*` lanes and `post-merge-test-mutation` so parked escalations do not freeze unrelated runs.
