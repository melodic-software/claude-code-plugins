---
bump: patch
---

### Fixed

- `/docs-naming:setup check` reports `FAIL key shape` for a key in `docs-naming.yaml`, `docs-naming.local.yaml` or the `file_names` option that the schema does not declare, such as `file_names: 5`. Before, the key was ignored, the defaults applied, and the check printed `PASS key shape`. `resolve-config.sh layers` lists such a key as `!inert:<key>` with the reason `unknown-key`.
