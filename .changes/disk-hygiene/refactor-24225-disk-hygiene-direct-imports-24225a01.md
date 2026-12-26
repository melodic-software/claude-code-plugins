---
bump: patch
---

### Changed

- Migrate `platform_fs`, `protection`, `plan_preview`, and their transitive lower-layer dependencies (`handles`, `state_io`, `rollup`, `plan_validation`, `policy_rules`, `root_children`) off the runtime `engine` facade proxy to direct imports, enforce dependency closure and acyclicity in `test_module_dependencies.py`, trim migrated-only exports from `facade_exports.py`, and move migrated test patches to their owning modules.
