---
bump: patch
---

### Changed

- The pin read-back follows `merge.pin-hold` in `docs/conventions/pr-pipeline.yaml`, read once at the default branch head by `babysit_merge_policy.pin_holds`: absent or false, `babysit_postmerge.py` fails and waits on no merge's lane pin, a read-back demotion record lifts once its pull request merged, and the promotion-evidence publisher counts no pin read-back failure (its `--pin-hold true|false` overrides the read). True, another value or an unreadable config restores each.
