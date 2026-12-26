---
bump: patch
---

### Changed

- Break the import cycles around `babysit_merge_policy_gh` and `babysit_merge_policy_types`, expose public GitHub helper names across sibling policy modules, remove facade imports from `babysit_merge_policy_green_main`, `babysit_check_inputs`, and `babysit_postmerge_suites`, and add an AST import-graph guard test.
